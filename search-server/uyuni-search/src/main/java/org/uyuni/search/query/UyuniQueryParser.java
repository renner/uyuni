/*
 * SPDX-FileCopyrightText: 2026 SUSE LLC
 *
 * SPDX-License-Identifier: GPL-2.0-only
 */
package org.uyuni.search.query;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

import org.apache.lucene.analysis.Analyzer;
import org.apache.lucene.analysis.TokenStream;
import org.apache.lucene.analysis.tokenattributes.CharTermAttribute;
import org.apache.lucene.index.Term;
import org.apache.lucene.queryparser.classic.ParseException;
import org.apache.lucene.queryparser.classic.QueryParser;
import org.apache.lucene.search.BooleanClause;
import org.apache.lucene.search.BooleanQuery;
import org.apache.lucene.search.Query;
import org.apache.lucene.search.QueryVisitor;
import org.apache.lucene.search.TermQuery;
import org.apache.lucene.search.TermRangeQuery;
import org.uyuni.search.index.NumberCodec;

/**
 * The classic Lucene query syntax, with the behavior of the old server (specification sections 5.2 to 5.4):
 *
 * <ul>
 *   <li>The text of a term is analyzed with the analyzer of its field. If that gives several tokens (all
 *       n-grams of a word, or the words of a phrase), the query is a boolean query over them. They are optional
 *       by default, so that near matches are found, and all required if {@code fineGrained} is set.</li>
 *   <li>A range with two bounds of 12 characters is a date range and compared as string.</li>
 *   <li>A range with two bounds of only digits is a number range, compared in the encoding of
 *       {@link NumberCodec}.</li>
 * </ul>
 */
public class UyuniQueryParser extends QueryParser {

    private static final int DATE_LENGTH = 12;
    private static final Pattern DIGITS = Pattern.compile("\\d+");

    private final boolean fineGrained;
    private final int minCompleteWordLength;
    private final Map<String, Boolean> expandedFields = new HashMap<>();
    private boolean droppedShortWord;

    /**
     * @param defaultField field of terms that name none
     * @param analyzer analyzer of the index
     * @param fineGrained true to require all n-grams of a term
     */
    public UyuniQueryParser(String defaultField, Analyzer analyzer, boolean fineGrained) {
        this(defaultField, analyzer, fineGrained, 0);
    }

    /**
     * A parser for the query of the complete matches of a loose search: all n-grams of a word, and all words
     * that are searched in the same field, are required (unless the query says OR). A text matches completely if
     * one of its fields does. Words shorter than {@code minCompleteWordLength} are
     * left out of text fields that are expanded into n-grams, as such a word matches any text that contains
     * these letters. Then {@link #hasDroppedShortWord()} is true and the query is no description of a
     * complete match.
     * @param defaultField field of terms that name none
     * @param analyzer analyzer of the index
     * @param minCompleteWordLength shortest word that can make a complete match
     * @return the parser
     */
    public static UyuniQueryParser forCompleteMatches(String defaultField, Analyzer analyzer,
            int minCompleteWordLength) {
        return new UyuniQueryParser(defaultField, analyzer, true, minCompleteWordLength);
    }

    private UyuniQueryParser(String defaultField, Analyzer analyzer, boolean fineGrained,
            int minCompleteWordLengthIn) {
        super(defaultField, analyzer);
        this.fineGrained = fineGrained;
        this.minCompleteWordLength = minCompleteWordLengthIn;
        // Lucene 2 split unquoted text at white space and combined the words with OR. Without this, the
        // words of name:(nginx static) would be analyzed together and all their n-grams required at once.
        setSplitOnWhitespace(true);
    }

    /**
     * The words of {@code name:(shared library)} are combined with OR by default, as in Lucene 2. For the complete
     * matches they are all required, the clauses of different fields stay alternatives.
     */
    @Override
    protected Query getBooleanQuery(List<BooleanClause> clauses) throws ParseException {
        if (minCompleteWordLength > 0 && clauses.size() > 1
                && clauses.stream().allMatch(clause -> clause.getOccur() == BooleanClause.Occur.SHOULD)) {
            Set<String> fields = new HashSet<>();
            for (BooleanClause clause : clauses) {
                clause.getQuery().visit(new QueryVisitor() {
                    @Override
                    public boolean acceptField(String field) {
                        fields.add(field);
                        return true;
                    }
                });
            }
            if (fields.size() == 1) {
                return super.getBooleanQuery(clauses.stream()
                        .map(clause -> new BooleanClause(clause.getQuery(), BooleanClause.Occur.MUST)).toList());
            }
        }
        return super.getBooleanQuery(clauses);
    }

    /** @return true if a short word was left out, see {@link #forCompleteMatches} */
    public boolean hasDroppedShortWord() {
        return droppedShortWord;
    }

    @Override
    protected Query getFieldQuery(String field, String queryText, boolean quoted) throws ParseException {
        if (queryText.length() < minCompleteWordLength && isExpandedIntoNgrams(field)) {
            droppedShortWord = true;
            return null;
        }
        List<String> tokens;
        try {
            tokens = analyze(field, queryText);
        }
        catch (IOException e) {
            throw new ParseException("Cannot analyze '" + queryText + "': " + e.getMessage());
        }
        if (tokens.isEmpty()) {
            return null;
        }
        if (tokens.size() == 1) {
            return new TermQuery(new Term(field, tokens.get(0)));
        }
        BooleanClause.Occur occur = fineGrained ? BooleanClause.Occur.MUST : BooleanClause.Occur.SHOULD;
        BooleanQuery.Builder builder = new BooleanQuery.Builder();
        for (String token : tokens) {
            builder.add(new TermQuery(new Term(field, token)), occur);
        }
        return builder.build();
    }

    @Override
    protected Query getRangeQuery(String field, String part1, String part2, boolean startInclusive,
            boolean endInclusive) throws ParseException {
        if (part1 != null && part2 != null) {
            if (part1.length() == DATE_LENGTH && part2.length() == DATE_LENGTH) {
                return TermRangeQuery.newStringRange(field, part1, part2, startInclusive, endInclusive);
            }
            if (isNumber(part1) && isNumber(part2)) {
                return TermRangeQuery.newStringRange(field, NumberCodec.encode(Long.parseLong(part1)),
                        NumberCodec.encode(Long.parseLong(part2)), startInclusive, endInclusive);
            }
        }
        return super.getRangeQuery(field, part1, part2, startInclusive, endInclusive);
    }

    /** Text fields are expanded into n-grams, keyword fields and word fields have one term per word. */
    private boolean isExpandedIntoNgrams(String field) throws ParseException {
        Boolean expanded = expandedFields.get(field);
        if (expanded == null) {
            try {
                expanded = analyze(field, "abcdefghij").size() > 5;
            }
            catch (IOException e) {
                throw new ParseException("Cannot analyze field " + field + ": " + e.getMessage());
            }
            expandedFields.put(field, expanded);
        }
        return expanded;
    }

    private static boolean isNumber(String text) {
        if (!DIGITS.matcher(text).matches()) {
            return false;
        }
        try {
            Long.parseLong(text);
            return true;
        }
        catch (NumberFormatException e) {
            return false;
        }
    }

    private List<String> analyze(String field, String text) throws IOException {
        List<String> tokens = new ArrayList<>();
        try (TokenStream stream = getAnalyzer().tokenStream(field, text)) {
            CharTermAttribute term = stream.addAttribute(CharTermAttribute.class);
            stream.reset();
            while (stream.incrementToken()) {
                tokens.add(term.toString());
            }
            stream.end();
        }
        return tokens;
    }
}

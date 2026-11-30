/*
 * SPDX-FileCopyrightText: 2026 SUSE LLC
 *
 * SPDX-License-Identifier: GPL-2.0-only
 */
package org.uyuni.search.index;

import java.util.Map;

import org.apache.lucene.analysis.Analyzer;
import org.apache.lucene.analysis.CharArraySet;
import org.apache.lucene.analysis.LowerCaseFilter;
import org.apache.lucene.analysis.TokenStream;
import org.apache.lucene.analysis.Tokenizer;
import org.apache.lucene.analysis.core.KeywordAnalyzer;
import org.apache.lucene.analysis.miscellaneous.PerFieldAnalyzerWrapper;
import org.apache.lucene.analysis.ngram.NGramTokenFilter;
import org.apache.lucene.analysis.standard.StandardAnalyzer;
import org.apache.lucene.analysis.standard.StandardTokenizer;
import org.apache.lucene.analysis.util.CharTokenizer;

/** The analyzers of the text analysis described in section 5.1 of the specification. */
public final class Analyzers {

    private final int minNgram;
    private final int maxNgram;

    /**
     * @param minNgramIn shortest n-gram ({@code search.min_ngram})
     * @param maxNgramIn longest n-gram ({@code search.max_ngram})
     */
    public Analyzers(int minNgramIn, int maxNgramIn) {
        this.minNgram = minNgramIn;
        this.maxNgram = maxNgramIn;
    }

    /**
     * Standard tokenization, lower case, then every token expanded into all of its n-grams.
     * @return the default text analyzer
     */
    public Analyzer ngram() {
        return new Analyzer() {
            @Override
            protected TokenStreamComponents createComponents(String fieldName) {
                Tokenizer source = new StandardTokenizer();
                return new TokenStreamComponents(source, grams(source));
            }

            @Override
            protected TokenStream normalize(String fieldName, TokenStream in) {
                return new LowerCaseFilter(in);
            }
        };
    }

    /**
     * Like {@link #ngram()}, but splits on white space, '.' and '-' only. Used for system name and hostname.
     * @return the server name analyzer
     */
    public Analyzer serverName() {
        return new Analyzer() {
            @Override
            protected TokenStreamComponents createComponents(String fieldName) {
                Tokenizer source = CharTokenizer.fromSeparatorCharPredicate(
                        c -> Character.isWhitespace(c) || c == '.' || c == '-');
                return new TokenStreamComponents(source, grams(source));
            }

            @Override
            protected TokenStream normalize(String fieldName, TokenStream in) {
                return new LowerCaseFilter(in);
            }
        };
    }

    /** @return analyzer that keeps the whole value as one, case sensitive token */
    public Analyzer keyword() {
        return new KeywordAnalyzer();
    }

    /** @return standard tokenization and lower case, without n-grams and without stop words */
    public Analyzer standard() {
        return new StandardAnalyzer(CharArraySet.EMPTY_SET);
    }

    /**
     * @param fallback analyzer for fields that are not listed
     * @param perField analyzers by field name
     * @return the analyzer for a whole index
     */
    public static Analyzer perField(Analyzer fallback, Map<String, Analyzer> perField) {
        return new PerFieldAnalyzerWrapper(fallback, perField);
    }

    private TokenStream grams(Tokenizer source) {
        return new NGramTokenFilter(new LowerCaseFilter(source), minNgram, maxNgram, false);
    }
}

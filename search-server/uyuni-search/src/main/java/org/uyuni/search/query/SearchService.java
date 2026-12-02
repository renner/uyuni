/*
 * SPDX-FileCopyrightText: 2026 SUSE LLC
 *
 * SPDX-License-Identifier: GPL-2.0-only
 */
package org.uyuni.search.query;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;
import org.apache.lucene.document.Document;
import org.apache.lucene.index.LeafReaderContext;
import org.apache.lucene.queryparser.classic.ParseException;
import org.apache.lucene.search.IndexSearcher;
import org.apache.lucene.search.Query;
import org.apache.lucene.search.ScoreDoc;
import org.apache.lucene.search.ScoreMode;
import org.apache.lucene.search.SimpleCollector;
import org.apache.lucene.search.TopDocs;
import org.apache.lucene.util.FixedBitSet;
import org.uyuni.search.Hit;
import org.uyuni.search.SearchException;
import org.uyuni.search.SearchException.Kind;
import org.uyuni.search.config.Settings;
import org.uyuni.search.index.IndexDefinition;
import org.uyuni.search.index.IndexDefinitions;
import org.uyuni.search.index.IndexStore;

/**
 * Parses and runs a query on one index, drops hits below the score thresholds and returns the hits ordered by
 * relevance. Visibility filtering is not done here, see {@code Visibility}.
 */
public class SearchService {

    private static final Logger LOG = LogManager.getLogger(SearchService.class);

    /** Upper bound of hits fetched from the engine per query. */
    private static final int MAX_FETCHED_HITS = 100_000;
    /** More boolean clauses than the Lucene default, a long text has up to 15 n-grams per character. */
    private static final int MAX_CLAUSES = 65_536;
    private static final int EXPLAINED_HITS = 10;
    private static final int FIRST_HITS_EXEMPT_FROM_THRESHOLD = 10;

    private final Map<String, IndexStore> stores;
    private final List<IndexDefinition> definitions;
    private final int maxHits;
    private final double scoreThreshold;
    private final double systemScoreThreshold;
    private final double errataScoreThreshold;
    private final double errataAdvisoryScoreThreshold;
    private final boolean explainResults;

    /**
     * @param storesIn the open indexes, by index name
     * @param definitionsIn the index definitions
     * @param settings the configuration
     */
    public SearchService(Map<String, IndexStore> storesIn, List<IndexDefinition> definitionsIn, Settings settings) {
        this.stores = storesIn;
        this.definitions = definitionsIn;
        this.maxHits = settings.getInt("search.max_hits_returned", 0);
        this.scoreThreshold = settings.getDouble("search.score_threshold", .5);
        this.systemScoreThreshold = settings.getDouble("search.system_score_threshold", .5);
        this.errataScoreThreshold = settings.getDouble("search.errata_score_threshold", .5);
        this.errataAdvisoryScoreThreshold = settings.getDouble("search.errata.advisory_score_threshold", .3);
        this.explainResults = settings.getBoolean("search.log.explain.results");
        IndexSearcher.setMaxClauseCount(MAX_CLAUSES);
    }

    /**
     * @param indexName an index name
     * @param queryText the query in Lucene syntax
     * @param fineGrained true to require all n-grams of a term
     * @return the hits, best first, with rank, score and matching field set
     * @throws SearchException if the query is invalid or the index cannot be read
     */
    public List<Hit> search(String indexName, String queryText, boolean fineGrained) throws SearchException {
        IndexDefinition definition = IndexDefinitions.byName(definitions, indexName)
                .orElseThrow(() -> new SearchException(Kind.INDEX, "Unknown index: " + indexName));
        IndexStore store = stores.get(indexName);
        Query query = parse(store, queryText, fineGrained);
        // In loose mode, hits that match completely are never cut, see isAccepted
        Query completeMatches = fineGrained ? null : parse(store, queryText, true);
        try {
            return store.search(searcher -> run(searcher, definition, query, completeMatches, queryText));
        }
        catch (IndexSearcher.TooManyClauses e) {
            throw new SearchException(Kind.QUERY, "Query is too complex: " + queryText, e);
        }
        catch (IOException e) {
            throw new SearchException(Kind.INDEX, e.getMessage(), e);
        }
    }

    private Query parse(IndexStore store, String queryText, boolean fineGrained) throws SearchException {
        try {
            return new UyuniQueryParser("name", store.queryAnalyzer(), fineGrained).parse(queryText);
        }
        catch (ParseException | IndexSearcher.TooManyClauses e) {
            throw new SearchException(Kind.QUERY, "Could not parse query: '" + queryText + "'", e);
        }
    }

    private List<Hit> run(IndexSearcher searcher, IndexDefinition definition, Query query, Query completeMatches,
            String queryText) throws IOException {
        int fetch = Math.max(1, Math.min(MAX_FETCHED_HITS, searcher.getIndexReader().maxDoc()));
        TopDocs top = searcher.search(query, fetch);
        String matchingField = MatchingField.fieldOf(query, queryText);
        String firstField = MatchingField.firstFieldName(queryText);

        // Lucene 2 normalized all scores to a top score of 1 if the best score was above 1, the returned scores
        // keep that. The thresholds are relative to the top score, see isScoreAcceptable.
        float topScore = top.scoreDocs.length > 0 ? top.scoreDocs[0].score : 1;
        float scale = topScore > 1.0f ? 1.0f / topScore : 1;

        FixedBitSet complete = completeMatches == null ? null : matchingDocuments(searcher, completeMatches);

        List<Hit> hits = new ArrayList<>();
        for (int rank = 0; rank < top.scoreDocs.length; rank++) {
            ScoreDoc scoreDoc = top.scoreDocs[rank];
            float score = scoreDoc.score * scale;
            if (maxHits > 0 && hits.size() >= maxHits) {
                break;
            }
            boolean isComplete = complete == null || complete.get(scoreDoc.doc);
            if (!isComplete && !isScoreAcceptable(definition.name(), scoreDoc.score / topScore, rank, firstField)) {
                continue;
            }
            Document doc = searcher.storedFields().document(scoreDoc.doc);
            Hit hit = definition.hit().apply(doc);
            hit.setRank(rank);
            hit.setScore(score);
            hit.setMatchingField(matchingField);
            hit.setMatchingFieldValue(MatchingField.valueOf(doc, matchingField));
            hits.add(hit);
            if (explainResults && rank < EXPLAINED_HITS) {
                LOG.debug("Hit {}: {}", hit, searcher.explain(query, scoreDoc.doc));
            }
        }
        return hits;
    }

    private static FixedBitSet matchingDocuments(IndexSearcher searcher, Query query) throws IOException {
        FixedBitSet matches = new FixedBitSet(searcher.getIndexReader().maxDoc());
        searcher.search(query, new SimpleCollector() {
            private int docBase;

            @Override
            protected void doSetNextReader(LeafReaderContext context) {
                docBase = context.docBase;
            }

            @Override
            public void collect(int doc) {
                matches.set(docBase + doc);
            }

            @Override
            public ScoreMode scoreMode() {
                return ScoreMode.COMPLETE_NO_SCORES;
            }
        });
        return matches;
    }

    /**
     * Cuts the weak tail of a loose search. A loose search matches every document that shares any n-gram with
     * the query, so most of the tail is noise. Hits that match completely (all n-grams of the query, what a
     * fine-grained search returns) are always kept, whatever field they match in. Other hits need a fraction of
     * the top score, the first hits are always kept. The old server used absolute thresholds, which depended on
     * how Lucene 2 normalized the score of a query and cut valid hits of queries with many clauses.
     */
    private boolean isScoreAcceptable(String indexName, float relativeScore, int rank, String firstField) {
        if (rank < FIRST_HITS_EXEMPT_FROM_THRESHOLD) {
            return true;
        }
        switch (indexName) {
            case "server":
            case "hwdevice":
            case "snapshotTag":
            case "serverCustomInfo":
                return relativeScore >= systemScoreThreshold;
            case "errata":
                return relativeScore >= ("name".equals(firstField) ? errataAdvisoryScoreThreshold
                        : errataScoreThreshold);
            default:
                return relativeScore >= scoreThreshold;
        }
    }
}

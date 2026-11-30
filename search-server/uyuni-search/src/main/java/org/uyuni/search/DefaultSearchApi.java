/*
 * SPDX-FileCopyrightText: 2026 SUSE LLC
 *
 * SPDX-License-Identifier: GPL-2.0-only
 */
package org.uyuni.search;

import java.util.List;

import org.uyuni.search.db.ErrataQueries;
import org.uyuni.search.db.Visibility;
import org.uyuni.search.indexing.IndexScheduler;
import org.uyuni.search.query.SearchService;

/** The search API on top of the Lucene indexes. */
public class DefaultSearchApi implements SearchApi {

    private final SearchService searchService;
    private final Visibility visibility;
    private final ErrataQueries errataQueries;
    private final IndexScheduler scheduler;

    /**
     * @param searchServiceIn runs queries
     * @param visibilityIn filters hits by what the user may see
     * @param errataQueriesIn the predefined database queries
     * @param schedulerIn the indexing jobs
     */
    public DefaultSearchApi(SearchService searchServiceIn, Visibility visibilityIn, ErrataQueries errataQueriesIn,
            IndexScheduler schedulerIn) {
        this.searchService = searchServiceIn;
        this.visibility = visibilityIn;
        this.errataQueries = errataQueriesIn;
        this.scheduler = schedulerIn;
    }

    @Override
    public List<Hit> search(long sessionId, String indexName, String query, boolean fineGrained)
            throws SearchException {
        List<Hit> hits = searchService.search(indexName, query, fineGrained);
        return Visibility.isFiltered(indexName) ? visibility.filter(sessionId, indexName, hits) : hits;
    }

    @Override
    public List<Hit> databaseSearch(long sessionId, String query) throws SearchException {
        return errataQueries.run(sessionId, query);
    }

    @Override
    public boolean updateIndex(String taskName) {
        return scheduler.updateNow(taskName);
    }
}

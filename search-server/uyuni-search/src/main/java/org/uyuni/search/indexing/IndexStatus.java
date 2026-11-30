/*
 * SPDX-FileCopyrightText: 2026 SUSE LLC
 *
 * SPDX-License-Identifier: GPL-2.0-only
 */
package org.uyuni.search.indexing;

import java.time.Duration;
import java.time.Instant;

/** What the last runs of one index did, for the health endpoint and the log. */
public final class IndexStatus {

    private volatile boolean running;
    private volatile boolean everSucceeded;
    private volatile Instant lastStart;
    private volatile Duration lastDuration;
    private volatile String lastError;

    /** Records the start of a run. */
    void started() {
        running = true;
        lastStart = Instant.now();
    }

    /** Records a successful run. */
    void succeeded() {
        running = false;
        everSucceeded = true;
        lastError = null;
        lastDuration = Duration.between(lastStart, Instant.now());
    }

    /**
     * Records a failed run.
     * @param error what went wrong
     */
    void failed(String error) {
        running = false;
        lastError = error;
        lastDuration = Duration.between(lastStart, Instant.now());
    }

    /** @return true while a run is in progress */
    public boolean isRunning() {
        return running;
    }

    /** @return true once a full run succeeded since the process started. Before, results may be partial. */
    public boolean hasCompletedFirstRun() {
        return everSucceeded;
    }

    /** @return start of the last run, or null */
    public Instant getLastStart() {
        return lastStart;
    }

    /** @return duration of the last finished run, or null */
    public Duration getLastDuration() {
        return lastDuration;
    }

    /** @return error of the last run, or null if it succeeded */
    public String getLastError() {
        return lastError;
    }
}

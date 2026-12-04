/*
 * SPDX-FileCopyrightText: 2026 SUSE LLC
 *
 * SPDX-License-Identifier: GPL-2.0-only
 */
package org.uyuni.search.index;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.HashSet;
import java.util.List;
import java.util.Set;

import org.junit.jupiter.api.Test;

class IndexDefinitionsTest {

    /** The object types of the old server in rhnIndexerWork. */
    private static final Set<String> OLD_SERVER = Set.of("package", "errata", "server", "hwdevice", "snapshot_tag",
            "server_custom_info", "xccdf_ident");

    @Test
    void theCheckpointsHaveTheirOwnNamesSoThatBothServersCanRunOnOneDatabase() {
        List<IndexDefinition> definitions = IndexDefinitions.all();
        Set<String> seen = new HashSet<>();
        for (IndexDefinition definition : definitions) {
            assertTrue(definition.objectType().startsWith("uyuni-search/"), definition.objectType());
            assertTrue(!OLD_SERVER.contains(definition.objectType()), definition.objectType());
            // the column is VARCHAR(40)
            assertTrue(definition.objectType().length() <= 40, definition.objectType());
            assertTrue(seen.add(definition.objectType()), "duplicate " + definition.objectType());
        }
        assertEquals(7, seen.size());
    }
}

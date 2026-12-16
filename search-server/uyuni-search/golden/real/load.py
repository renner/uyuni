#!/usr/bin/python3
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
"""Turns the metadata of real repositories into SQL that replaces the packages, errata and CVEs of a database
seeded with ../seed.sql. Systems, devices, tags and users stay synthetic.

Usage: load.py DIR > load.sql
DIR holds, per repository NAME, NAME-primary.xml and NAME-updateinfo.xml (see README.md). Streams the files,
the output is the SQL for psql, with COPY data inline. It also writes names.txt and advisories.tsv into DIR, the
sample of real names and titles that compare.py draws its queries from (--real DIR).
"""
import re
import sys
from xml.etree import ElementTree as ET

# repository -> channels of seed.sql: 5000001 org 1 public, 5000002 org 2 public, 5000003 org 1 private
REPOSITORIES = {
    "l156-oss": (5000001,),
    "l156-upd-oss": (5000001,),
    "l156-nonoss": (5000003,),
    "l156-upd-sle": (5000002, 5000003),
    "l160-oss": (5000001,),
}
# of these repositories every third package is in no channel at all, nobody can see it
PARTLY_UNASSIGNED = {"l160-oss"}
FIRST_ID = 6000000
ADVISORY_TYPES = {"security": "Security Advisory", "recommended": "Bug Fix Advisory",
                  "optional": "Bug Fix Advisory", "feature": "Product Enhancement Advisory",
                  "enhancement": "Product Enhancement Advisory", "bugfix": "Bug Fix Advisory"}
COMMON = "{http://linux.duke.edu/metadata/common}"


def esc(value):
    """COPY text format. NULL is \\N."""
    if value is None:
        return "\\N"
    return (value.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r"))


def copy(out, table, columns, rows):
    out.write(f"COPY {table} ({', '.join(columns)}) FROM STDIN;\n")
    for row in rows:
        out.write("\t".join(esc(None if v is None else str(v)) for v in row) + "\n")
    out.write("\\.\n")


def packages(directory, out):
    names, evrs, archs, seen = {}, {}, {}, {}
    package_rows, channel_rows = [], set()
    for repository, channels in REPOSITORIES.items():
        path = f"{directory}/{repository}-primary.xml"
        count = 0
        for _, element in ET.iterparse(path):
            if element.tag != COMMON + "package":
                continue
            arch = element.findtext(COMMON + "arch")
            if arch not in ("src", "nosrc"):
                version = element.find(COMMON + "version")
                epoch = None if version.get("epoch") in (None, "", "0") else version.get("epoch")
                checksum = element.findtext(COMMON + "checksum")
                if checksum not in seen:
                    name_id = names.setdefault(element.findtext(COMMON + "name"), FIRST_ID + len(names) + 1)
                    evr_id = evrs.setdefault((epoch, version.get("ver"), version.get("rel")),
                                             FIRST_ID + len(evrs) + 1)
                    arch_id = archs.setdefault(arch, FIRST_ID + len(archs) + 1)
                    seen[checksum] = FIRST_ID + len(seen) + 1
                    package_rows.append((seen[checksum], name_id, evr_id, arch_id,
                                         element.find(COMMON + "size").get("package"), seen[checksum],
                                         element.findtext(COMMON + "summary"),
                                         element.findtext(COMMON + "description")))
                package_id = seen[checksum]
                if repository not in PARTLY_UNASSIGNED or package_id % 3 != 0:
                    channel_rows.update((channel, package_id) for channel in channels)
                count += 1
            element.clear()
        print(f"{repository}: {count} packages", file=sys.stderr)
    with open(f"{directory}/names.txt", "w", encoding="utf-8") as sample:
        sample.write("\n".join(sorted(names)) + "\n")
    copy(out, "tmp_name", ["id", "name"], ((i, n) for n, i in names.items()))
    copy(out, "tmp_evr", ["id", "epoch", "version", "release"], ((i, *k) for k, i in evrs.items()))
    copy(out, "tmp_arch", ["id", "label"], ((i, a) for a, i in archs.items()))
    copy(out, "tmp_package", ["id", "name_id", "evr_id", "arch_id", "size", "checksum_id", "summary",
                              "description"], package_rows)
    copy(out, "rhnChannelPackage", ["channel_id", "package_id"], (((c, p) for c, p in sorted(channel_rows))))
    print(f"{len(package_rows)} packages, {len(names)} names, {len(evrs)} versions", file=sys.stderr)


def errata(directory, out):
    errata_rows, cves, links, channel_rows = [], {}, set(), set()
    numbers = {}
    for repository, channels in REPOSITORIES.items():
        try:
            tree = ET.iterparse(f"{directory}/{repository}-updateinfo.xml")
        except FileNotFoundError:
            continue
        count = 0
        for _, element in tree:
            if element.tag != "update":
                continue
            advisory = element.findtext("id")
            if advisory not in numbers:
                number = numbers.setdefault(advisory, FIRST_ID + len(numbers) + 1)
                issued = element.find("issued")
                errata_rows.append((number, advisory, ADVISORY_TYPES.get(element.get("type"), "Bug Fix Advisory"),
                                    element.findtext("release") or "openSUSE", element.findtext("title"),
                                    (element.findtext("description") or "").strip(),
                                    issued.get("date") if issued is not None else "0"))
                for reference in element.iter("reference"):
                    if reference.get("type") == "cve" and reference.get("id"):
                        cve = reference.get("id").upper()
                        links.add((number, cves.setdefault(cve, FIRST_ID + len(cves) + 1)))
            channel_rows.update((channel, numbers[advisory]) for channel in channels)
            count += 1
            element.clear()
        print(f"{repository}: {count} updates", file=sys.stderr)
    with open(f"{directory}/advisories.tsv", "w", encoding="utf-8") as sample:
        for row in errata_rows:
            sample.write(f"{row[1]}\t{row[4]}\n")
    copy(out, "tmp_errata", ["id", "advisory", "type", "product", "synopsis", "description", "issued"],
         errata_rows)
    copy(out, "rhnCVE", ["id", "name"], ((i, n) for n, i in cves.items()))
    copy(out, "rhnErrataCVE", ["errata_id", "cve_id"], sorted(links))
    copy(out, "rhnChannelErrata", ["channel_id", "errata_id"], sorted(channel_rows))
    print(f"{len(errata_rows)} errata, {len(cves)} CVEs", file=sys.stderr)


def main():
    directory = sys.argv[1]
    out = sys.stdout
    out.write("""SET session_replication_role = replica;
DELETE FROM rhnChannelErrata; DELETE FROM rhnChannelPackage; DELETE FROM rhnErrataCVE; DELETE FROM rhnCVE;
DELETE FROM rhnErrata; DELETE FROM rhnPackage; DELETE FROM rhnPackageArch; DELETE FROM rhnPackageEVR;
DELETE FROM rhnPackageName; DELETE FROM rhnIndexerWork;
CREATE TEMP TABLE tmp_name (id numeric, name text);
CREATE TEMP TABLE tmp_evr (id numeric, epoch text, version text, release text);
CREATE TEMP TABLE tmp_arch (id numeric, label text);
CREATE TEMP TABLE tmp_package (id numeric, name_id numeric, evr_id numeric, arch_id numeric, size numeric,
                               checksum_id numeric, summary text, description text);
CREATE TEMP TABLE tmp_errata (id numeric, advisory text, type text, product text, synopsis text,
                              description text, issued bigint);
""")
    packages(directory, out)
    errata(directory, out)
    out.write("""INSERT INTO rhnPackageName (id, name) SELECT id, name FROM tmp_name;
INSERT INTO rhnPackageEVR (id, epoch, version, release, evr)
    SELECT id, epoch, version, release, ROW(epoch, version, release, 'rpm')::evr_t FROM tmp_evr;
INSERT INTO rhnPackageArch (id, label, name, arch_type_id) SELECT id, label, label, 1 FROM tmp_arch;
INSERT INTO rhnPackage (id, name_id, evr_id, package_arch_id, package_size, checksum_id, summary, description)
    SELECT id, name_id, evr_id, arch_id, size, checksum_id, NULLIF(left(summary, 4000), ''), NULLIF(left(description, 4000), '')
    FROM tmp_package;
INSERT INTO rhnErrata (id, advisory, advisory_type, advisory_name, advisory_rel, product, synopsis, solution,
                       description, topic, issue_date, update_date)
    SELECT id, advisory, type, advisory, 1, left(product, 64), left(synopsis, 4000), 'Update the affected packages.',
           left(description, 4000), left(synopsis, 4000), to_timestamp(issued), to_timestamp(issued)
    FROM tmp_errata;
RESET session_replication_role;
ANALYZE;
""")


if __name__ == "__main__":
    main()

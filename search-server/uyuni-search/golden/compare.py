#!/usr/bin/python3
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
"""Replays search requests, as the Java server builds them, against the old and the new search server and
compares the sets of returned ids (specification section 10). Scores are not compared, the order only loosely.

Usage: compare.py [--old URL] [--new URL] [--verbose] [--only SUBSTRING]
Seed the database first with seed.sql, see README.md.
"""
import argparse
import random
import re
import sys
import time
from datetime import datetime, timedelta, timezone
from xml.parsers.expat import ExpatError
from xmlrpc.client import Fault, ProtocolError, ServerProxy

# sessions of seed.sql: users of org 1 and 2, and a session that does not exist
SESSIONS = {"org1": "7000000000001", "org1-limited": "7000000000002", "org2": "7000000000003", "nobody": "7000000000099"}
LONG_MAX = 9223372036854775807
AND_ARCHES = " AND (arch:x86_64 arch:noarch )"


def minute(moment):
    return moment.strftime("%Y%m%d%H%M")


def mutate(word, rng):
    """A typical typo: a missing, a doubled, a replaced or a transposed character."""
    position = rng.randrange(1, len(word) - 1)
    kind = rng.choice(["delete", "double", "replace", "swap"])
    if kind == "delete":
        return word[:position] + word[position + 1:]
    if kind == "double":
        return word[:position] + word[position] + word[position:]
    if kind == "replace":
        return word[:position] + rng.choice("abcdefghijklmnopqrstuvwxyz") + word[position + 1:]
    return word[:position] + word[position + 1] + word[position] + word[position + 2:]


def real_package_queries(directory):
    """Package queries from the names of real repositories, in the shapes of PackageSearchHelper."""
    rng = random.Random(42)
    names = open(f"{directory}/names.txt", encoding="utf-8").read().split("\n")
    names = [n for n in names if len(n) > 4 and re.fullmatch(r"[A-Za-z0-9_.+-]+", n)]
    terms = rng.sample(names, 45)
    terms += ["kernel", "python", "devel", "firefox", "java", "postgresql", "systemd", "zypper", "docs", "lib",
              "gcc", "vi", "qt", "go", "python311-pip", "libxml2-2", "glibc-2.38", "kernel-default-base",
              "web browser", "text editor", "command line", "xml parser", "shared library", "development files"]
    typed = [mutate(n, rng) for n in rng.sample(names, 25)]
    for term in terms + typed:
        for fine in (False, True):
            yield ("package", f"(name:({term})^2 summary:({term}) filename:({term}))", fine, "org1")
        yield ("package", f"(name:({term})^2 description:({term}) filename:({term})){AND_ARCHES}", False, "org1")
        yield ("package", f"(name:({term}) filename:({term}))", False, "org2")


def real_errata_queries(directory):
    """Errata queries from real advisories, in the shapes of ErrataSearchAction."""
    rng = random.Random(43)
    rows = [line.split("\t") for line in open(f"{directory}/advisories.tsv", encoding="utf-8").read().split("\n")
            if line]
    words = ["kernel", "openssl", "security update", "curl", "firefox", "python", "important", "vulnerability",
             "memory", "buffer overflow", "recommended update", "CVE-2024-2961", "denial of service", "libxml2"]
    words += [mutate(w, rng) for w in ("kernel", "openssl", "firefox", "vulnerability", "python")]
    for word in words:
        for fine in (False, True):
            yield ("errata", f"(description:({word}) topic:({word}) solution:({word}) notes:({word}) "
                             f"product:({word}) name:({word}) synopsis:({word}))", fine, "org1")
    for advisory, _ in rng.sample(rows, 20):
        escaped = advisory.replace(":", "\\:")
        for fine in (False, True):
            yield ("errata", f"(name:({escaped}))", fine, "org1")
    for advisory, _ in rng.sample(rows, 6):
        yield ("errata", f"(name:({advisory.split(':')[0].replace(':', chr(92) + ':')}))", False, "org1")


def package_queries():
    terms = ["kernel", "kernel-default", "openssl", "python3", "vim", "libxml2", "devel", "tools", "glibc",
             "ssh", "postgresql-doc", "nginx static", "java", "zypper", "salt", "curl devel", "kernel AND doc",
             "5.14", "xml", "Kernel", "systemd-libs", "gcc-static", "util"]
    for term in terms:
        for fine in (False, True):
            yield ("package", f"(name:({term})^2 summary:({term}) filename:({term}))", fine, "org1")
            yield ("package", f"(name:({term})^2 description:({term}) filename:({term})){AND_ARCHES}", fine, "org1")
        yield ("package", f"(name:({term}) filename:({term}))", False, "org2")
        yield ("package", f"(name:({term}) filename:({term}))", True, "nobody")
    for term in ["kernel", "openssl"]:  # package lookups of the system search
        yield ("package", f"filename:({term}*)", True, "org1")
        yield ("package", f"name:({term}) filename:({term})", False, "org1")
    yield ("package", "arch:x86_64", True, "org1")
    yield ("package", "name:(kernel) NOT arch:noarch", True, "org1")
    yield ("package", "epoch:1", True, "org1")


def errata_queries():
    terms = ["kernel", "openssl", "flaw", "CVE-2022-1500", "scheduler", "security update", "python3 zypper",
             "reboot", "SUSE Linux Enterprise", "important", "query planner", "curl"]
    for term in terms:
        for fine in (False, True):
            yield ("errata", f"(description:({term}) topic:({term}) solution:({term}) notes:({term}) "
                             f"product:({term}) name:({term}) synopsis:({term}))", fine, "org1")
    for advisory in ["SUSE-SU-2022\\:1234", "SUSE-RU-2023\\:300", "SUSE-FU-2021\\:2", "SUSE-SU", "2024"]:
        for fine in (False, True):
            yield ("errata", f"(name:({advisory}))", fine, "org1")
        yield ("errata", f"(name:({advisory}))", True, "org2")
    yield ("errata", "(name:(SUSE-SU-2022\\:1234))", True, "nobody")


def system_queries():
    now = datetime.now(timezone.utc)
    long_ago = datetime(1970, 1, 1, tzinfo=timezone.utc)
    month = now - timedelta(days=30)
    for term in ["web", "web-001", "db", "example", "lab.suse.de", "Production", "build host", "ci-0"]:
        yield ("server", f"name:({term}) description:({term})", False, "org1")
        yield ("server", f"name:({term}) description:({term})", True, "org2")
    for term in ["12", "1234", "50"]:
        yield ("server", f"system_id:({term})", True, "org1")
    for term in ["web", "db-0", "example.com", "prod"]:
        yield ("server", f"hostname:({term})", True, "org1")
    for term in ["10.1.0.5", "10.2", "10.0.*", "10.3.1.*", "192"]:
        yield ("server", f"ipaddr:({term})", True, "org1")
    yield ("server", "cpuModel:(Xeon)", True, "org1")
    yield ("server", "cpuModel:(EPYC)", False, "org1")
    for column in ("ram", "cpuMHz", "cpuNumberOfCpus"):
        for upper in (1024, 4096, 2993, 8):
            yield ("server", f"{column}:{{0 TO {upper}}}", True, "org1")
            yield ("server", f"{column}:{{{upper} TO {LONG_MAX}}}", True, "org1")
    yield ("server", f'checkin:["{minute(long_ago)}" TO "{minute(month)}"]', True, "org1")
    yield ("server", f'registered:{{"{minute(month - timedelta(days=400))}" TO "{minute(now)}"}}', True, "org1")
    for field, term in [("dmiSystem", "PowerEdge"), ("dmiBiosVendor", "Dell"), ("dmiAsset", "asset-12"),
                        ("runningKernel", "5.14"), ("city", "Nuremberg"), ("country", "DE"), ("state", "Bavaria"),
                        ("building", "HQ"), ("room", "room-2"), ("rack", "rack-3"), ("address1", "Maxfeld")]:
        yield ("server", f"{field}:({term})", True, "org1")
    for term in ["Ethernet", "Gigabit", "VGA", "xHCI"]:
        yield ("hwdevice", f"description:({term})", True, "org1")
    yield ("hwdevice", "driver:(e1000e)", True, "org1")
    yield ("hwdevice", "vendorId:(8086)", True, "org1")
    yield ("hwdevice", "deviceId:(1012)", True, "org1")
    for term in ["rack", "team", "INC1", "CC-10", "ops@example.com"]:
        yield ("serverCustomInfo", f"value:({term})", True, "org1")
    for term in ["upgrade", "golden", "before-upgrade-5", "stable"]:
        yield ("snapshotTag", f"name:({term})", True, "org1")


def other_queries():
    for query in ["identifier:(CVE-2020-1234)", "identifier:(CVE-2021-1500 OR CVE-2022-1700)",
                  "identifier:(CVE-2019)", "identifier:(cve-2020-1000)", "identifier:(1234)"]:
        yield ("xccdfIdent", query, True, "org1")


def database_queries():
    for query in ["listErrataByCVE:(%cve-2020-1%)", "listErrataByCVE:(%cve-2021-10%)",
                  "listErrataByCVE:(%nothing%)",
                  "listErrataByIssueDateRange:(2021-01-01 00:00:00, 2021-12-31 23:59:59)",
                  "listErrataByIssueDateRange:(2025-06-01 00:00:00, 2025-06-30 23:59:59)"]:
        yield ("db", query, None, "org1")
        yield ("db", query, None, "org2")


def call(server, index, query, fine, session):
    """Returns (list of results, fault code or None, seconds)."""
    start = time.monotonic()
    try:
        if index == "db":
            results = server.db.search(SESSIONS[session], "errata", query)
        else:
            results = server.index.search(SESSIONS[session], index, query, fine)
        return results, None, time.monotonic() - start
    except Fault as fault:
        return [], fault.faultCode, time.monotonic() - start
    except (ExpatError, OSError, ProtocolError) as error:
        # for example the old server answering nothing after an OutOfMemoryError
        return [], f"no answer: {type(error).__name__}", time.monotonic() - start


def key(index, result):
    """The old server numbers custom info by concatenating server and key id, the new one by <server>-<key>."""
    if index == "serverCustomInfo":
        return result["serverId"] + "/" + result["value"]
    return result["id"]


def compare(old, new, request, verbose):
    index, query, fine, session = request
    old_results, old_fault, old_time = call(old, *request)
    new_results, new_fault, new_time = call(new, *request)
    old_ids = [key(index, r) for r in old_results]
    new_ids = [key(index, r) for r in new_results]
    only_old = [i for i in old_ids if i not in set(new_ids)]
    only_new = [i for i in new_ids if i not in set(old_ids)]
    same_set = not only_old and not only_new and old_fault == new_fault
    top1 = (old_ids[:1] == new_ids[:1]) if old_ids and new_ids else None
    top10 = len(set(old_ids[:10]) & set(new_ids[:10])) / max(1, min(10, len(old_ids), len(new_ids)))
    status = "same" if same_set else "DIFF"
    label = f"{index}/{session}/{'fine' if fine else 'loose' if fine is False else '-'}"
    print(f"{status:4} {label:28} old={len(old_ids):5} new={len(new_ids):5} only-old={len(only_old):4} "
          f"only-new={len(only_new):4} top1={'-' if top1 is None else 'y' if top1 else 'N'} "
          f"top10={top10:.1f} {old_time:.2f}s/{new_time:.2f}s  {query[:70]}")
    if (verbose or not same_set) and (old_fault or new_fault or only_old or only_new):
        names = {key(index, r): r["name"] for r in old_results + new_results}
        if old_fault != new_fault:
            print(f"     fault old={old_fault} new={new_fault}")
        for title, ids in (("only old", only_old), ("only new", only_new)):
            if ids:
                print(f"     {title}: " + ", ".join(f"{i} ({names.get(i, '')})" for i in ids[:6])
                      + (" ..." if len(ids) > 6 else ""))
    return same_set, old_ids, new_ids, top1


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--old", default="http://127.0.0.1:2828/RPC2")
    parser.add_argument("--new", default="http://127.0.0.1:2929/RPC2")
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--real", metavar="DIR", help="use package and errata queries made from the real data "
                        "of load.py in DIR (names.txt, advisories.tsv)")
    parser.add_argument("--only", default="", help="only requests whose query or index contains this text")
    args = parser.parse_args()
    old, new = ServerProxy(args.old), ServerProxy(args.new)

    generators = [system_queries, other_queries, database_queries]
    if args.real:
        generators = [lambda: real_package_queries(args.real), lambda: real_errata_queries(args.real)] + generators
    else:
        generators = [package_queries, errata_queries] + generators
    requests = [r for generator in generators for r in generator()]
    requests = [r for r in requests if args.only in r[0] or args.only in r[1]]
    results = [compare(old, new, request, args.verbose) for request in requests]

    same = sum(1 for r in results if r[0])
    nonempty = [r for r in results if r[1] and r[2]]
    top1 = sum(1 for r in nonempty if r[3])
    print(f"\n{len(results)} requests, {same} with identical id sets, {len(results) - same} different; "
          f"top hit equal in {top1} of {len(nonempty)} requests where both returned something")
    return 0 if same == len(results) else 1


if __name__ == "__main__":
    sys.exit(main())

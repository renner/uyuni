#!/usr/bin/python3
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
"""Measures recall and noise of loose package searches on real names, for the old and the new server.

For a query word, the ground truth is what a fine-grained search for the intended word finds, which means every
package that contains the word completely. A loose search should find these, also for a misspelled word, and as
little else as possible ("noise"). Recall of correctly spelled words is therefore 1 by construction on a server
that always keeps complete matches, the informative numbers are the noise and the recall for misspellings.

Usage: measure.py DIR     (DIR as for compare.py --real)
"""
import random
import re
import sys
from xmlrpc.client import ServerProxy

sys.path.insert(0, "..")
from compare import SESSIONS, mutate  # noqa: E402

OLD, NEW = ServerProxy("http://127.0.0.1:2828/RPC2"), ServerProxy("http://127.0.0.1:2929/RPC2")


def query(term):
    return f"(name:({term})^2 summary:({term}) filename:({term}))"


def ids(server, term, fine):
    return {r["id"] for r in server.index.search(SESSIONS["org1"], "package", query(term), fine)}


def main():
    rng = random.Random(7)
    names = [n for n in open(f"{sys.argv[1]}/names.txt", encoding="utf-8").read().split("\n")
             if len(n) > 5 and re.fullmatch(r"[a-z][a-z0-9]+", n)]
    words = rng.sample(names, 30)
    cases = [(w, w) for w in words] + [(mutate(w, rng), w) for w in words]
    print(f"{'typed':24} {'intended':24} {'truth':>6} | {'old recall/noise':>18} | {'new recall/noise':>18}")
    totals = {"plain": [0, 0, 0, 0, 0], "typo": [0, 0, 0, 0, 0]}
    for typed, intended in cases:
        truth = ids(NEW, intended, True)
        if not truth:
            continue
        row = []
        for server in (OLD, NEW):
            found = ids(server, typed, False)
            row.append((len(found & truth) / len(truth), len(found - truth)))
        kind = totals["typo" if typed != intended else "plain"]
        kind[0] += 1
        for position, (recall, noise) in enumerate(row):
            kind[1 + 2 * position] += recall
            kind[2 + 2 * position] += noise
        print(f"{typed:24} {intended:24} {len(truth):6} | {row[0][0]:6.2f} /{row[0][1]:8} | {row[1][0]:6.2f} /{row[1][1]:8}")
    for kind, (count, old_r, old_n, new_r, new_n) in totals.items():
        if count:
            print(f"\n{kind} queries ({count}): old recall {old_r / count:.2f} noise {old_n / count:.0f}   "
                  f"new recall {new_r / count:.2f} noise {new_n / count:.0f}")


if __name__ == "__main__":
    main()

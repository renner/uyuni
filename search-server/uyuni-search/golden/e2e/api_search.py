#!/usr/bin/python3
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
"""Runs the search methods of the XML-RPC API of a running Uyuni server, which go through the real Java code that
talks to the search server (PackageSearchHelper, SystemSearchHelper), and saves what they return.

  api_search.py run OUT.json [--url URL] [--user admin] [--password admin]
  api_search.py compare OLD.json NEW.json

Run it once with the old search server and once with uyuni-search, then compare. The queries are made from the
packages of the channels of the server, with misspellings. Only the order of the first hits and the sets are compared.
"""
import argparse
import json
import random
import ssl
import sys
from xmlrpc.client import Fault, ServerProxy


def mutate(word, rng):
    position = rng.randrange(1, len(word) - 1)
    kind = rng.choice(["delete", "double", "replace", "swap"])
    if kind == "delete":
        return word[:position] + word[position + 1:]
    if kind == "double":
        return word[:position] + word[position] + word[position:]
    if kind == "replace":
        return word[:position] + rng.choice("abcdefghijklmnopqrstuvwxyz") + word[position + 1:]
    return word[:position] + word[position + 1] + word[position] + word[position + 2:]


def describe(package):
    return f"{package['name']}-{package['version']}-{package['release']}.{package['arch']}"


def requests(session, packages):
    """(label, method, arguments) of all calls."""
    rng = random.Random(11)
    names = sorted({p["name"] for p in packages if len(p["name"]) > 5})
    sample = names[::max(1, len(names) // 14)][:14]
    words = sample + ["kernel", "python", "firefox", "docs", "lib", "go", "qt", "vi"]
    typed = [mutate(n, rng) for n in rng.sample(names, 8)]
    for word in words + typed:
        yield f"name:{word}", "packages.search.name", [session, word]
        yield f"nameAndSummary:{word}", "packages.search.nameAndSummary", [session, word]
        yield f"nameAndDescription:{word}", "packages.search.nameAndDescription", [session, word]
    for query in ["name:python* AND arch:x86_64", "summary:codec", "name:(gstreamer plugins)", "name:kernel OR name:firefox",
                  "description:library AND NOT name:devel", "filename:7zip*", "epoch:1", "version:25*"]:
        yield f"advanced:{query}", "packages.search.advanced", [session, query]


def run(args):
    server = ServerProxy(args.url, context=ssl._create_unverified_context())
    session = server.auth.login(args.user, args.password)
    results = {}
    try:
        channels = server.channel.listAllChannels(session)
        packages = [p for c in channels for p in server.channel.software.listAllPackages(session, c["label"])]
        for label, method, params in requests(session, packages):
            try:
                found = getattr(server, method.split(".")[0])
                for part in method.split(".")[1:]:
                    found = getattr(found, part)
                hits = [describe(p) for p in found(*params)]
                results[label] = {"hits": hits}
            except Fault as fault:
                results[label] = {"fault": f"{fault.faultCode}: {fault.faultString[:120]}"}
    finally:
        server.auth.logout(session)
    with open(args.out, "w", encoding="utf-8") as out:
        json.dump(results, out, indent=1, sort_keys=True)
    answered = sum(1 for r in results.values() if r.get("hits"))
    print(f"{len(results)} calls, {answered} with hits, {sum(1 for r in results.values() if 'fault' in r)} faults -> {args.out}")


def compare(args):
    old, new = (json.load(open(path, encoding="utf-8")) for path in (args.old, args.new))
    same = 0
    for label in sorted(old):
        o, n = old[label], new.get(label, {"fault": "missing"})
        if "fault" in o or "fault" in n:
            status = "same" if o.get("fault") == n.get("fault") else "DIFF"
            line = f"{status:4} {label:55} fault old={o.get('fault')} new={n.get('fault')}"
        else:
            only_old = sorted(set(o["hits"]) - set(n["hits"]))
            only_new = sorted(set(n["hits"]) - set(o["hits"]))
            status = "same" if not only_old and not only_new else "DIFF"
            top = "y" if o["hits"][:1] == n["hits"][:1] else "N"
            line = (f"{status:4} {label:55} old={len(o['hits']):4} new={len(n['hits']):4} only-old={len(only_old):3} "
                    f"only-new={len(only_new):3} top1={top}")
            if only_old or only_new:
                line += f"\n       only old: {only_old[:3]}\n       only new: {only_new[:3]}"
        same += status == "same"
        print(line)
    print(f"\n{len(old)} calls, {same} with the same hits")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(required=True)
    run_parser = commands.add_parser("run")
    run_parser.add_argument("out")
    run_parser.add_argument("--url", default="https://localhost/rpc/api")
    run_parser.add_argument("--user", default="admin")
    run_parser.add_argument("--password", default="admin")
    run_parser.set_defaults(handler=run)
    compare_parser = commands.add_parser("compare")
    compare_parser.add_argument("old")
    compare_parser.add_argument("new")
    compare_parser.set_defaults(handler=compare)
    args = parser.parse_args()
    args.handler(args)


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yi Ding
# SPDX-License-Identifier: GPL-2.0-only
"""Which KUnit suites and cases the rewrite drivers register.

  rewrite-kunit-manifest.py TREE                 compare a tree with the manifest
  rewrite-kunit-manifest.py --update TREE        write the manifest from a tree
  rewrite-kunit-manifest.py --console LOG TREE   compare a tree with what a guest ran

The manifest, rewrite-kunit-manifest.tsv, has a line "suite<TAB>case" for every
case. It is what a booted kernel must have run. Never edit it: change the tests,
then run --update.
"""
import argparse
import difflib
import pathlib
import re
import sys

MANIFEST = pathlib.Path(__file__).with_name("rewrite-kunit-manifest.tsv")
HEADER = "# Written by rewrite-kunit-manifest.py --update TREE. Do not edit.\n"
DRIVERS = {"mpp-rewrite": "rk_mpp_rewrite_", "rga-rewrite": "rk_rga_rewrite_"}
# A case that is commented out does not run. Strings stay: they name the suites.
COMMENT = re.compile(r'("(?:\\.|[^"\\\n])*")|/\*.*?\*/|//[^\n]*', re.S)
SUITE = re.compile(r"struct kunit_suite (\w+) = \{(.*?)\n\};", re.S)
CASE = re.compile(r"\bKUNIT_CASE\w*\(\s*(\w+)")
RESULT = re.compile(r"(?:\[[^]]*\] ?)*( *)(?:not )?ok \d+ (?:- )?(\S+)")
CUT_LINE = re.compile(r"[^\n]*\n\*\* replaying previous printk message \*\*\n")


def registered(tree):
    """[(suite, case)] of a kernel tree. Each file has at most one suite."""
    rows, owner = [], {}
    for driver, prefix in DRIVERS.items():
        directory = pathlib.Path(tree, "drivers/video/rockchip", driver)
        if not directory.is_dir():
            sys.exit(f"{directory}: missing")
        for path in sorted(directory.glob("*.c")):
            text = COMMENT.sub(r"\1", path.read_text())
            cases, suites = CASE.findall(text), SUITE.findall(text)
            if not cases and not suites:
                continue
            if len(suites) != 1:
                sys.exit(f"{path}: has {len(cases)} cases and {len(suites)} suites")
            variable, body = suites[0]
            name = re.search(r'\.name = "([^"]+)"', body)
            name = name[1] if name else variable
            if not name.startswith(prefix):
                sys.exit(f"{path}: the name of suite {name} must begin with {prefix}")
            if name in owner:
                sys.exit(f"{path}: suite {name} is in {owner[name].name}, too")
            if not re.search(rf"kunit_test_suites?\([^)]*\b{variable}\b", text):
                sys.exit(f"{path}: suite {name} is not registered")
            owner[name] = path
            rows += [(name, case) for case in cases]
    if not rows:
        sys.exit(f"{tree}: no KUnit cases")
    return rows


def ran(console):
    """[(suite, case)] that have a result in a console log."""
    # The serial console repeats a line that it had to cut short.
    text = CUT_LINE.sub("", pathlib.Path(console).read_text(errors="replace"))
    rows, pending = [], []
    for line in text.splitlines():
        match = RESULT.match(line)
        if not match or "# SKIP" in line:
            continue
        if len(match[1]) == 4:
            pending.append(match[2])
        elif not match[1]:
            rows += [(match[2], case) for case in pending]
            pending = []
    return rows


def compare(want, have, want_name, have_name):
    """The order of the cases in a suite counts, that of the suites does not."""
    want, have = (["\t".join(row) for row in sorted(rows, key=lambda row: row[0])]
                  for rows in (want, have))
    diff = list(difflib.unified_diff(want, have, want_name, have_name, lineterm="", n=0))
    print("\n".join(diff) if diff else f"PASS: {have_name} has every case of {want_name}")
    return bool(diff)


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--update", action="store_true")
    parser.add_argument("--console", metavar="LOG")
    parser.add_argument("--manifest", type=pathlib.Path, default=MANIFEST)
    parser.add_argument("tree", metavar="TREE")
    args = parser.parse_args()
    rows = registered(args.tree)
    if args.console:
        return compare(rows, ran(args.console), args.tree, args.console)
    if args.update:
        args.manifest.write_text(HEADER + "".join(f"{s}\t{c}\n" for s, c in rows))
        return 0
    listed = [tuple(line.split("\t")) for line in args.manifest.read_text().splitlines()
              if not line.startswith("#")]
    return compare(listed, rows, args.manifest.name, args.tree)


if __name__ == "__main__":
    sys.exit(main())

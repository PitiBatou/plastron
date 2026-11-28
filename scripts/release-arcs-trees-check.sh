#!/bin/sh
# Checks scripts/release-arcs-trees.sh on trees made here: clean and at arc-s
# passes; another commit or an uncommitted change is refused, unless
# RELEASE_ANY=1, which says so on the tree's line.
set -u
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
R=scripts/release-arcs-trees.sh
fails=0
t() {
	if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
}
g() { git -C "$T/tree" -c user.name=check -c user.email=check@invalid "$@" > /dev/null 2>&1; }

mkdir -p "$T/tree" "$T/cores"
echo core > "$T/cores/one_libretro.so"
git init -q -b arc-s "$T/tree"
echo a > "$T/tree/file"
g add file; g commit -m one
out=$(sh $R "$T/cores" "$T/tree" 2> /dev/null)
t "clean and at arc-s: passes, the tree and the core listed" \
	'[ $? -eq 0 ] && echo "$out" | grep -q "^tree [0-9a-f]\{40\} (arc-s)$" && echo "$out" | grep -q "  one_libretro.so$"'

echo b >> "$T/tree/file"
sh $R "$T/cores" "$T/tree" > /dev/null 2>&1
t "an uncommitted change: refused" '[ $? -ne 0 ]'
echo c > "$T/tree/new"
g checkout file
sh $R "$T/cores" "$T/tree" > /dev/null 2>&1
t "an untracked file: refused" '[ $? -ne 0 ]'
rm "$T/tree/new"

g checkout -b arc-s-dev
echo d >> "$T/tree/file"; g commit -am two
sh $R "$T/cores" "$T/tree" > /dev/null 2>&1
t "past arc-s: refused" '[ $? -ne 0 ]'
out=$(RELEASE_ANY=1 sh $R "$T/cores" "$T/tree" 2> /dev/null)
t "RELEASE_ANY=1: passes, and says not arc-s" '[ $? -eq 0 ] && echo "$out" | grep -q "(arc-s-dev, not arc-s)$"'

if [ $fails -ne 0 ]; then echo "$fails release-arcs-trees check(s) failed"; exit 1; fi
echo "ok: an ARC-S release is built from clean trees at arc-s"

#!/bin/sh
# What an ARC-S release is built from, checked and written down (make
# release-arcs): each tree given must be clean and at its arc-s branch's tip,
# the build that ran on the device, or nothing is built. Prints one line a
# tree (name, commit, branch) and the SHA-256 of each core in CORES, for the
# release's BUILDINFO.
#
#   sh scripts/release-arcs-trees.sh CORES TREE...
#
# RELEASE_ANY=1 builds from the trees as they stand, for a trial: each line
# then says what is off (not arc-s, uncommitted changes).
set -eu
cores=$1
shift
bad=0
for t; do
	name=${t##*/}
	head=$(git -C "$t" rev-parse HEAD 2> /dev/null) || { echo "release-arcs: $t is not a git tree" >&2; exit 1; }
	note=
	[ "$head" = "$(git -C "$t" rev-parse --verify -q arc-s || true)" ] || note="$note, not arc-s"
	[ -z "$(git -C "$t" status --porcelain)" ] || note="$note, uncommitted changes"
	echo "$name $head ($(git -C "$t" rev-parse --abbrev-ref HEAD)$note)"
	if [ -n "$note" ]; then
		bad=1
		echo "release-arcs: $name: ${note#, }" >&2
	fi
done
for c in "$cores"/*_libretro.so; do
	[ -f "$c" ] || continue
	echo "$(sha256sum < "$c" | cut -d' ' -f1)  ${c##*/}"
done
if [ $bad -ne 0 ] && [ "${RELEASE_ANY:-0}" != 1 ]; then
	echo "release-arcs: a release is built from clean trees at arc-s (RELEASE_ANY=1 for a trial build)" >&2
	exit 1
fi

#!/bin/sh
# Checks the parts of scripts/update-arcs-card.sh that need no card: a root
# filesystem cut short, or one that isn't a squashfs, is refused before the
# prompt (squashfs_whole, taken from the script itself). The writes need a
# block device and sudo, and have no check here.
set -u
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
U=scripts/update-arcs-card.sh
fails=0
eval "$(sed -n '/^squashfs_whole() {/,/^}/p' $U)"
t() {
	if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
}

# A squashfs superblock by hand: the magic, then bytes used (little-endian,
# 8 bytes at offset 40), in a file of $2 bytes
image() {
	head -c "$2" /dev/zero > "$T/img"
	printf hsqs | dd of="$T/img" conv=notrunc status=none
	printf "$(printf '\\%03o\\%03o\\%03o\\%03o' $(($1 & 255)) $(($1 >> 8 & 255)) $(($1 >> 16 & 255)) $(($1 >> 24 & 255)))" |
		dd of="$T/img" bs=1 seek=40 conv=notrunc status=none
}

image 70000 73728
t "a whole squashfs, padded to 4 KB: accepted" 'squashfs_whole "$T/img" 73728'
image 70000 40960
t "one cut short: refused" '! squashfs_whole "$T/img" 40960'
image 70000 131072
t "one with more after it than padding: refused" '! squashfs_whole "$T/img" 131072'
head -c 73728 /dev/zero > "$T/img"
t "not a squashfs: refused" '! squashfs_whole "$T/img" 73728'

sh -n $U || { echo "FAIL syntax"; fails=$((fails + 1)); }
if [ $fails -ne 0 ]; then echo "$fails update-arcs-card check(s) failed"; exit 1; fi
echo "ok: update-arcs-card refuses a root filesystem that isn't whole"

#!/bin/sh
# The device's half of scripts/deploy-arcs-boot.sh: run on the RG ARC-S, in
# steps, so the live kernel and device tree are never renamed until their
# replacements are on the boot partition whole, and any rename that fails is
# undone. scripts/deploy-arcs-boot-check.sh tests it on the host.
#
#   arcs-boot-swap.sh prepare MNT PART DTB NEED_KB
#       the boot partition PART mounted read-write at MNT, Image.lz4 and
#       device_trees/DTB found there, earlier .new files removed, NEED_KB
#       free (the .prev files removed for room if they must be)
#   (then the deploy script writes Image.lz4.new and device_trees/DTB.new)
#   arcs-boot-swap.sh commit MNT DTB IMAGE_SHA256 DTB_SHA256
#       the .new files checked as the card holds them; then Image.lz4 -> Image.lz4.prev,
#       Image.lz4.new -> Image.lz4, the same for the DTB, each step undone,
#       last first, if a
#       later one fails; synced and unmounted. A dropped SSH connection
#       doesn't stop it halfway, nor its undo (HUP and PIPE ignored: the
#       undo's first words go to a pipe nobody reads any more).
#   arcs-boot-swap.sh abort MNT DTB
#       the .new files removed, the partition unmounted
#   arcs-boot-swap.sh status MNT DTB
#       what is on the partition, for a look after a lost connection
#
# Power lost during commit's four renames can leave Image.lz4 or the DTB
# missing: the card then needs a reader, to rename Image.lz4.prev (or the
# DTB's .prev) back. Anywhere else, the live files are as they were.
set -u
MOUNTS=${MOUNTS:-/proc/mounts}
DROP=${DROP:-/proc/sys/vm/drop_caches}

say() { echo "arcs-boot-swap: $*" >&2; }

prepare() {
	mnt=$1 part=$2 dtb=$3 need=$4
	mkdir -p "$mnt" || return 1
	if ! grep -q " $mnt " "$MOUNTS"; then
		mount -t vfat "$part" "$mnt" || { say "$part would not mount at $mnt"; return 1; }
	fi
	grep -q "^$part $mnt " "$MOUNTS" || { say "$mnt isn't $part"; return 1; }
	mount -o remount,rw "$mnt" || { say "$mnt would not remount read-write"; return 1; }
	[ -s "$mnt/Image.lz4" ] || { say "no Image.lz4 on $part: not the boot partition, or it needs a look"; return 1; }
	[ -s "$mnt/device_trees/$dtb" ] || { say "no device_trees/$dtb on $part"; return 1; }
	rm -f "$mnt/Image.lz4.new" "$mnt/device_trees/$dtb.new"
	if [ "$(free_kb "$mnt")" -lt "$need" ]; then
		say "room for the new files made by removing the .prev ones"
		rm -f "$mnt/Image.lz4.prev" "$mnt/device_trees/$dtb.prev"
	fi
	[ "$(free_kb "$mnt")" -ge "$need" ] || { say "$need KB needed, $(free_kb "$mnt") KB free"; return 1; }
}

free_kb() {
	df -k "$1" | awk 'NR == 2 { print $4 }'
}

commit() {
	mnt=$1 dtb=$2 isum=$3 dsum=$4
	trap '' HUP PIPE
	i=$mnt/Image.lz4 d=$mnt/device_trees/$dtb
	# Hashed from the card, not from the cache the transfer just filled
	sync
	echo 3 2> /dev/null > "$DROP"
	if ! printf '%s  %s\n%s  %s\n' "$isum" "$i.new" "$dsum" "$d.new" | sha256sum -c > /dev/null 2>&1; then
		say "the new files didn't arrive whole: nothing changed"
		abort "$mnt" "$dtb"
		return 1
	fi
	# The four steps, each undone in reverse when a later one fails
	step=0
	mv "$i" "$i.prev" && step=1 &&
		mv "$i.new" "$i" && step=2 &&
		mv "$d" "$d.prev" && step=3 &&
		mv "$d.new" "$d" && step=4
	if [ $step -lt 4 ]; then
		say "a rename failed after $step of 4: undoing"
		bad=0
		[ $step -ge 3 ] && { mv "$d.prev" "$d" || bad=1; }
		[ $step -ge 2 ] && { mv "$i" "$i.new" || bad=1; }
		[ $step -ge 1 ] && { mv "$i.prev" "$i" || bad=1; }
		rm -f "$i.new" "$d.new"
		sync
		[ $bad -eq 0 ] && say "undone: the previous files are live" ||
			say "UNDO FAILED: look at $mnt (status) before the device reboots"
		umount "$mnt"
		return 1
	fi
	sync
	umount "$mnt" || say "$mnt would not unmount (synced)"
}

abort() {
	rm -f "$1/Image.lz4.new" "$1/device_trees/$2.new"
	sync
	umount "$1" 2> /dev/null
	return 0
}

status() {
	grep -q " $1 " "$MOUNTS" || mount -t vfat -o ro /dev/mmcblk1p1 "$1" || return 1
	ls -l "$1" "$1/device_trees"
	sha256sum "$1/Image.lz4" "$1/device_trees/$2" 2> /dev/null
}

cmd=${1:-}
[ $# -gt 0 ] && shift
case $cmd in
prepare) [ $# -eq 4 ] && prepare "$@" ;;
commit) [ $# -eq 4 ] && commit "$@" ;;
abort) [ $# -eq 2 ] && abort "$@" ;;
status) [ $# -eq 2 ] && status "$@" ;;
*) say "usage: prepare|commit|abort|status ..."; exit 2 ;;
esac

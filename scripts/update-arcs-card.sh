#!/bin/sh
# Updates a recognized, unmounted ARC-S card from make arcs: the root
# filesystem goes to partition 2 and is read back, and only the kernel, DTB
# and extlinux.conf on partition 1 are replaced. The partition table, bootloader,
# other boot files (the battery log) and the data partition stay as they are.
# A whole out/arcs-sdcard.img would restore the image's table without the data
# partition, which the next boot then makes and formats afresh: whole images
# are for new cards only.
#
#   sh scripts/update-arcs-card.sh /dev/sdX
#   sh scripts/update-arcs-card.sh --verify /dev/sdX
#
# Refuses a card whose partition UUIDs (board/arcs/genimage.cfg) or boot label
# don't match, or with anything mounted; shows what it found and asks before
# writing with sudo.
#
# --verify writes nothing: for a card taken out and put back after an update,
# it compares partition 2 and the three boot files with the files that update
# wrote (out/arcs-update), read from the card itself, and says whether the
# bootloader is the image's. A write that never reached a card once passed a
# compare made before the card came out.
set -eu
cd "$(dirname "$0")/.."

VERIFY=
[ "${1:-}" = --verify ] && { VERIFY=1; shift; }
CARD=${1:-}
VOLUME=plastron-work
IMAGE=plastron-builder
DTB=rk3566-anbernic-rg-arc-s.dtb
OUT=out/arcs-update

die() {
	echo "update-arcs-card: $*" >&2
	exit 1
}

# $1 a squashfs of $2 bytes, whole: its magic, and the length its superblock
# gives (bytes used, 8 bytes at offset 40), which mksquashfs pads to 4 KB
squashfs_whole() {
	[ "$(head -c 4 "$1" | tr -d '\0')" = hsqs ] || return 1
	used=$(od -An -tu8 -j40 -N8 "$1" | tr -d ' ')
	[ "$used" -gt 96 ] && [ "$used" -le "$2" ] && [ $(($2 - used)) -lt 4096 ]
}

# Partition 2 against rootfs.squashfs ($root_size bytes), past the page cache
root_matches() {
	want=$(sha256sum < "$OUT/rootfs.squashfs" | cut -d' ' -f1)
	got=$(sudo dd if="$P2" bs=4M count=$(( (root_size + 4194303) / 4194304 )) iflag=direct status=none |
		head -c "$root_size" | sha256sum | cut -d' ' -f1)
	[ "$got" = "$want" ] || die "$P2 doesn't read back as rootfs.squashfs"
	echo "rootfs: OK"
}

# The three boot files on partition 1, mounted at $mnt, read from the card
boot_matches() {
	sudo sh -c 'echo 3 > /proc/sys/vm/drop_caches'
	for f in Image.lz4 "device_trees/$DTB" extlinux/extlinux.conf; do
		[ "$(sha256sum < "$OUT/${f##*/}")" = "$(sudo sha256sum < "$mnt/$f")" ] ||
			die "$f on $P1 doesn't match the build's"
		echo "$f: OK"
	done
}

# Whether sectors 64-32767 are the bootloader images carry
# (board/arcs/bootloader/region.sha256)
bootloader_state() {
	region=$(sudo dd if="$CARD" bs=1M skip=32768 count=16744448 \
		iflag=skip_bytes,count_bytes,direct status=none | sha256sum | cut -d' ' -f1)
	if [ "$region" = "$(cut -d' ' -f1 buildroot/board/arcs/bootloader/region.sha256)" ]; then
		echo "Bootloader: the image's"
	else
		echo "Bootloader: another ($region); scripts/write-arcs-bootloader.sh writes the image's"
	fi
}

[ -n "$CARD" ] || die "usage: sh scripts/update-arcs-card.sh [--verify] /dev/sdX"
# Ours, or nothing is written (scripts/arcs-card-layout.sh)
. scripts/arcs-card-layout.sh
arcs_card_check "$CARD"

if [ -n "$VERIFY" ]; then
	for f in rootfs.squashfs Image.lz4 "$DTB" extlinux.conf; do
		[ -s "$OUT/$f" ] || die "no $OUT/$f: nothing to compare the card with"
	done
	root_size=$(stat -c %s "$OUT/rootfs.squashfs")
	echo "Comparing $CARD with $OUT (TortOS payload $(cat "$OUT/BUILD" 2> /dev/null || echo unknown)); nothing is written."
	root_matches
	mnt=$(mktemp -d)
	sudo mount -t vfat -o ro "$P1" "$mnt"
	trap 'sudo umount "$mnt" 2>/dev/null; rmdir "$mnt"' EXIT
	boot_matches
	sudo umount "$mnt"
	rmdir "$mnt"
	trap - EXIT
	bootloader_state
	echo "Verified: the card holds that build."
	exit 0
fi

# The build's files, out of the Docker volume, and only from a build that
# ended: post-image.sh makes sdcard.img last, so a root filesystem or kernel
# newer than it is one still being built, or left by a build that failed.
# BUILD is the TortOS payload's stamp (tortos-stamp)
mkdir -p "$OUT"
docker run --rm -v "$VOLUME":/work:ro -v "$PWD/$OUT":/out --user root "$IMAGE" \
	sh -c "cd /work/output-arcs/images &&
		[ sdcard.img -nt rootfs.squashfs ] && [ sdcard.img -nt Image.lz4 ] &&
		cp Image.lz4 $DTB extlinux.conf rootfs.squashfs /out/ &&
		sed -n 's/^BUILD=//p' ../target/etc/init.d/tortos-stamp > /out/BUILD &&
		chown $(id -u):$(id -g) /out/Image.lz4 /out/$DTB /out/extlinux.conf /out/rootfs.squashfs /out/BUILD" ||
	die "no finished build in $VOLUME (output-arcs/images): run make arcs, and wait for one that is running"

root_size=$(stat -c %s "$OUT/rootfs.squashfs")
squashfs_whole "$OUT/rootfs.squashfs" "$root_size" ||
	die "$OUT/rootfs.squashfs isn't a whole squashfs: build again"
p2_size=$(lsblk -bdno SIZE "$P2")
[ "$root_size" -le "$p2_size" ] ||
	die "rootfs.squashfs ($root_size bytes) is bigger than $P2 ($p2_size bytes)"

echo "Card: $CARD, $(lsblk -dno MODEL,SIZE "$CARD" | tr -s ' ')"
lsblk -o NAME,SIZE,LABEL,PARTUUID "$CARD"
# Left as it is by an update, so said: extlinux.conf and Image.lz4 are made
# for the image's bootloader
bootloader_state
echo
echo "Build: TortOS payload $(cat "$OUT/BUILD"), rootfs.squashfs of $(date -r "$OUT/rootfs.squashfs" '+%Y-%m-%d %H:%M')"
echo "Will write rootfs.squashfs ($root_size bytes) over $P2, and Image.lz4, $DTB"
echo "and extlinux.conf onto $P1. Nothing else changes."
printf 'Type yes to go on: '
read -r answer
[ "$answer" = yes ] || die "nothing written"
# Still that card, after the copy and the wait: a reader that dropped off
# would have dd make a file named like its partition
arcs_card_check "$CARD"

# Direct I/O for writing and read-back, so a page-cache hit cannot pass for a
# completed card write.
sudo dd if="$OUT/rootfs.squashfs" of="$P2" bs=4M oflag=direct conv=fsync status=progress
root_matches

# The three boot files, each checked on the card before it's unmounted
mnt=$(mktemp -d)
sudo mount -t vfat "$P1" "$mnt"
trap 'sudo umount "$mnt" 2>/dev/null; rmdir "$mnt"' EXIT
sudo cp "$OUT/Image.lz4" "$mnt/Image.lz4"
sudo cp "$OUT/$DTB" "$mnt/device_trees/$DTB"
sudo cp "$OUT/extlinux.conf" "$mnt/extlinux/extlinux.conf"
sync
# Reads from the card, not the cache the copies just filled
boot_matches
# The uncompressed kernel cards had before Image.lz4: nothing boots it now
sudo rm -f "$mnt/Image" "$mnt/Image.prev"
sudo umount "$mnt"
rmdir "$mnt"
trap - EXIT
echo "Updated. The card can come out. Back in, sh scripts/update-arcs-card.sh --verify $CARD"
echo "compares it again without writing."

#!/bin/sh
# Update a recognized, unmounted ARC-S card from make arcs: write/read-verify
# rootfs partition 2 and replace only kernel, DTB and extlinux.conf on
# partition 1. Preserve partition layout, bootloader and data. Validate
# UUIDs/label and confirm before sudo writes. Usage: sh scripts/update-arcs-
# card.sh /dev/sdX. Whole-image writes are for fresh cards; they can discard
# the existing data-partition layout.
# else on the card changes: not the partition table, not the bootloader, not
# the other files on the boot partition (the battery log), not the data
# partition after them. Writing the whole out/arcs-sdcard.img instead would
# put the image's partition table back, without the data partition, and the
# next boot would make and format it afresh: whole-image writes are for new
# cards only.
#
#   sh scripts/update-arcs-card.sh /dev/sdX
#
# It checks the card is one of ours first, by the partition UUIDs fixed in
# board/arcs/genimage.cfg and the boot partition's label, and refuses
# otherwise, or if anything on it is mounted. It shows what it found and asks
# before writing. The writing needs root: it asks for it with sudo.
set -eu
cd "$(dirname "$0")/.."

CARD=${1:-}
VOLUME=plastron-work
IMAGE=plastron-builder
DTB=rk3566-anbernic-rg-arc-s.dtb
OUT=out/arcs-update

die() {
	echo "update-arcs-card: $*" >&2
	exit 1
}

[ -n "$CARD" ] || die "usage: sh scripts/update-arcs-card.sh /dev/sdX"
# Ours, or nothing is written (scripts/arcs-card-layout.sh)
. scripts/arcs-card-layout.sh
arcs_card_check "$CARD"

# The build's files, out of the Docker volume
mkdir -p "$OUT"
docker run --rm -v "$VOLUME":/work:ro -v "$PWD/$OUT":/out --user root "$IMAGE" \
	sh -c "cd /work/output-arcs/images &&
		cp Image $DTB extlinux.conf rootfs.squashfs /out/ &&
		chown $(id -u):$(id -g) /out/Image /out/$DTB /out/extlinux.conf /out/rootfs.squashfs"

root_size=$(stat -c %s "$OUT/rootfs.squashfs")
p2_size=$(lsblk -bdno SIZE "$P2")
[ "$root_size" -le "$p2_size" ] ||
	die "rootfs.squashfs ($root_size bytes) is bigger than $P2 ($p2_size bytes)"

echo "Card: $CARD, $(lsblk -dno MODEL,SIZE "$CARD" | tr -s ' ')"
lsblk -o NAME,SIZE,LABEL,PARTUUID "$CARD"
echo
echo "Will write rootfs.squashfs ($root_size bytes) over $P2, and Image, $DTB"
echo "and extlinux.conf onto $P1. Nothing else changes."
printf 'Type yes to go on: '
read -r answer
[ "$answer" = yes ] || die "nothing written"

# Use direct I/O for writing and readback verification so a page-cache hit
# cannot masquerade as a completed card write.
sudo dd if="$OUT/rootfs.squashfs" of="$P2" bs=4M oflag=direct conv=fsync status=progress
want=$(sha256sum < "$OUT/rootfs.squashfs" | cut -d' ' -f1)
got=$(sudo dd if="$P2" bs=4M count=$(( (root_size + 4194303) / 4194304 )) iflag=direct status=none |
	head -c "$root_size" | sha256sum | cut -d' ' -f1)
[ "$got" = "$want" ] || die "$P2 doesn't read back as rootfs.squashfs"
echo "rootfs: OK"

# The three boot files, each checked on the card before it's unmounted
mnt=$(mktemp -d)
sudo mount -t vfat "$P1" "$mnt"
trap 'sudo umount "$mnt" 2>/dev/null; rmdir "$mnt"' EXIT
sudo cp "$OUT/Image" "$mnt/Image"
sudo cp "$OUT/$DTB" "$mnt/device_trees/$DTB"
sudo cp "$OUT/extlinux.conf" "$mnt/extlinux/extlinux.conf"
sync
# Read from the card, not the cache the copies just filled
sudo sh -c 'echo 3 > /proc/sys/vm/drop_caches'
for f in Image "device_trees/$DTB" extlinux/extlinux.conf; do
	[ "$(sha256sum < "$OUT/${f##*/}")" = "$(sudo sha256sum < "$mnt/$f")" ] ||
		die "$f on $P1 doesn't match the build's"
	echo "$f: OK"
done
sudo umount "$mnt"
rmdir "$mnt"
trap - EXIT
echo "Updated. The card can come out."

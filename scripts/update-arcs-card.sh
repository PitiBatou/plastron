#!/bin/sh
# Updates an RG ARC-S card in place from the last make arcs, on the PC, with
# the card in a reader: the root filesystem (squashfs, only its own length, as
# what's after it in the partition is never read) to partition 2, and on the boot
# partition (1) only the kernel, the device tree and extlinux.conf. Nothing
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
BOOT_UUID=3d4531bb-dc78-4f7a-a996-10bb7da5608b
ROOT_UUID=ba3dd5af-74fe-4dce-9aff-471a5312e2ea

die() {
	echo "update-arcs-card: $*" >&2
	exit 1
}

[ -n "$CARD" ] || die "usage: sh scripts/update-arcs-card.sh /dev/sdX"
[ -b "$CARD" ] || die "$CARD is not a block device"
case $CARD in
*[0-9]) P1=${CARD}p1 P2=${CARD}p2 ;;	# /dev/mmcblk0, /dev/nvme0n1
*) P1=${CARD}1 P2=${CARD}2 ;;		# /dev/sdg
esac

# Ours, or nothing is written
[ "$(lsblk -dno PARTUUID "$P1" 2>/dev/null)" = $BOOT_UUID ] ||
	die "$P1 isn't an ARC-S boot partition (partition UUID)"
[ "$(lsblk -dno LABEL "$P1" 2>/dev/null)" = ARCSBOOT ] ||
	die "$P1 isn't labelled ARCSBOOT"
[ "$(lsblk -dno PARTUUID "$P2" 2>/dev/null)" = $ROOT_UUID ] ||
	die "$P2 isn't an ARC-S root partition (partition UUID)"
if lsblk -no MOUNTPOINTS "$CARD" | grep -q .; then
	die "something on $CARD is mounted (unmount it first: udisksctl unmount -b $P1)"
fi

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

# The root, then read back to check it: both past the page cache (oflag and
# iflag=direct), or the check can pass on what was never written (CLAUDE.md,
# Cards: a plain dd and cmp once passed with nothing on the card)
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

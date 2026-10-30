#!/bin/sh
# Kernel-only iterations on the RG ARC-S, without writing a card: puts the
# kernel and device tree from the last make arcs onto the running device's
# boot partition over SSH (ssh arcs), keeping the ones they replace as
# Image.prev and rk3566-anbernic-rg-arc-s.dtb.prev. Changes to the root
# filesystem still need a card written from out/arcs-sdcard.img.
#
#   sh scripts/deploy-arcs-boot.sh
#
# It doesn't reboot the device; it prints the command to.
#
# The boot partition is mounted at /tmp/boot, as the root is read-only and
# /tmp is RAM. The current files are renamed to .prev before the new ones go
# on, as the 64 MB partition can't hold three kernels, and put back if the
# new ones don't arrive whole. scp -O: the device's scp is dropbear's, which
# speaks only the original SCP protocol, not OpenSSH's default SFTP.
set -eu
cd "$(dirname "$0")/.."

VOLUME=plastron-work
IMAGE=plastron-builder
DTB=rk3566-anbernic-rg-arc-s.dtb
OUT=out/arcs-boot
PART=/dev/mmcblk1p1
MNT=/tmp/boot

# The build output is in the Docker volume: copy the two files out
mkdir -p "$OUT"
docker run --rm -v "$VOLUME":/work:ro -v "$PWD/$OUT":/out --user root "$IMAGE" \
	sh -c "cp /work/output-arcs/images/Image /work/output-arcs/images/$DTB /out/ &&
		chown $(id -u):$(id -g) /out/Image /out/$DTB"
# What the device should have afterwards, by its own paths
(cd "$OUT" && sha256sum Image && sha256sum "$DTB" | sed "s|  |  device_trees/|") > "$OUT/SHA256SUMS"
cat "$OUT/SHA256SUMS"

ssh arcs "set -e
	mkdir -p $MNT
	grep -q ' $MNT ' /proc/mounts || mount -t vfat $PART $MNT
	mv $MNT/Image $MNT/Image.prev
	mv $MNT/device_trees/$DTB $MNT/device_trees/$DTB.prev"

restore() {
	echo "the new files didn't arrive whole: putting the previous ones back" >&2
	ssh arcs "mv $MNT/Image.prev $MNT/Image
		mv $MNT/device_trees/$DTB.prev $MNT/device_trees/$DTB
		sync; umount $MNT" || echo "restoring failed too: the device needs a look before it reboots" >&2
	exit 1
}

scp -O -q "$OUT/Image" arcs:"$MNT/Image" || restore
scp -O -q "$OUT/$DTB" arcs:"$MNT/device_trees/$DTB" || restore
ssh arcs "cd $MNT && sha256sum -c" < "$OUT/SHA256SUMS" || restore
ssh arcs "sync && umount $MNT"

echo "Deployed. To boot it: ssh arcs reboot"

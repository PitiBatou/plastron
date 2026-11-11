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
# The device's half is scripts/arcs-boot-swap.sh, copied to its /tmp first:
# the boot partition mounted at /tmp/boot (the root is read-only, /tmp is
# RAM), the new files written beside the live ones as .new, checked against
# their SHA-256, and only then renamed in, any failed rename undone. The live
# files stay in place through every earlier step, and a step that fails
# removes the .new files. The 64 MB partition holds two kernels: the .prev
# ones go first when there isn't room for the new. Sent with cat over SSH:
# the device has no scp server. scripts/deploy-arcs-boot-check.sh tests both
# halves on the host (make check-arcs).
#
# ARCS_HOST, ARCS_BOOT_MNT, ARCS_BOOT_SWAP and ARCS_BOOT_OUT are for that
# test: the host to reach, the mount point, where the helper goes, and a
# folder already holding Image and the DTB.
set -eu
cd "$(dirname "$0")/.."

VOLUME=plastron-work
IMAGE=plastron-builder
DTB=rk3566-anbernic-rg-arc-s.dtb
HOST=${ARCS_HOST:-arcs}
PART=/dev/mmcblk1p1
MNT=${ARCS_BOOT_MNT:-/tmp/boot}
SWAP=${ARCS_BOOT_SWAP:-/tmp/arcs-boot-swap.sh}

die() {
	echo "deploy-arcs-boot: $*" >&2
	exit 1
}

if [ -n "${ARCS_BOOT_OUT:-}" ]; then
	OUT=$ARCS_BOOT_OUT
else
	# The build output is in the Docker volume: copy the two files out
	OUT=out/arcs-boot
	mkdir -p "$OUT"
	rm -f "$OUT/Image" "$OUT/$DTB"
	docker run --rm -v "$VOLUME":/work:ro -v "$PWD/$OUT":/out --user root "$IMAGE" \
		sh -c "cp /work/output-arcs/images/Image /work/output-arcs/images/$DTB /out/ &&
			chown $(id -u):$(id -g) /out/Image /out/$DTB"
fi
[ -s "$OUT/Image" ] || die "no $OUT/Image: build first (make arcs)"
[ -s "$OUT/$DTB" ] || die "no $OUT/$DTB: build first (make arcs)"
isum=$(sha256sum < "$OUT/Image" | cut -d' ' -f1)
dsum=$(sha256sum < "$OUT/$DTB" | cut -d' ' -f1)
need=$(( ($(wc -c < "$OUT/Image") + $(wc -c < "$OUT/$DTB")) / 1024 + 1024 ))
echo "Image $isum"
echo "$DTB $dsum"

ssh "$HOST" "cat > $SWAP" < scripts/arcs-boot-swap.sh || die "couldn't reach $HOST: nothing changed"
ssh "$HOST" "sh $SWAP prepare $MNT $PART $DTB $need" || die "the device isn't ready: nothing changed"

abort() {
	ssh "$HOST" "sh $SWAP abort $MNT $DTB" ||
		echo "deploy-arcs-boot: couldn't remove the .new files; the live ones are untouched" >&2
	die "$1: nothing changed"
}
ssh "$HOST" "cat > $MNT/Image.new" < "$OUT/Image" || abort "Image didn't arrive"
ssh "$HOST" "cat > $MNT/device_trees/$DTB.new" < "$OUT/$DTB" || abort "the DTB didn't arrive"
if ! ssh "$HOST" "sh $SWAP commit $MNT $DTB $isum $dsum"; then
	echo "deploy-arcs-boot: not deployed. If the connection dropped rather than the device saying" >&2
	echo "why, look before rebooting: ssh $HOST sh $SWAP status $MNT $DTB" >&2
	exit 1
fi

echo "Deployed. To boot it: ssh $HOST reboot"

#!/bin/sh
# Deploys the latest ARC-S kernel and DTB over ssh arcs, without writing a
# card.
#
#   sh scripts/deploy-arcs-boot.sh
#
# arcs-boot-swap.sh, copied to the device, stages them as .new beside the
# live files on the boot partition (mounted at /tmp/boot), checks their
# SHA-256, then renames them in, undoing any failed rename; the replaced
# files stay as .prev. The partition holds two kernels, so older .prev files
# go first when space is short. Files are sent with cat: the device has no
# scp server. It prints the reboot command and never reboots by itself. Root
# filesystem changes need a card update. ARCS_HOST, ARCS_BOOT_MNT,
# ARCS_BOOT_SWAP and ARCS_BOOT_OUT are for deploy-arcs-boot-check.sh.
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

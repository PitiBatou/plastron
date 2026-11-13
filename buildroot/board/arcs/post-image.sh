#!/bin/sh
# Assembles the image from the checked-in ARC-S bootloader artifacts, sectors
# 64-32767 checked against their recorded region hash. Artifact
# provenance is documented in THIRD-PARTY.md.
set -eu
BOARD_DIR=$(dirname "$0")

(cd "$BOARD_DIR/bootloader" && sha256sum -c --quiet SHA256SUMS)
cp "$BOARD_DIR/bootloader/idbloader.bin" "$BOARD_DIR/bootloader/uboot.itb" \
	"$BOARD_DIR/extlinux.conf" "$BINARIES_DIR/"
# A 16 MiB ext4 state image with fixed UUID/hash seed and SOURCE_DATE_EPOCH
# (default 0), for persistent Bluetooth state.
rm -f "$BINARIES_DIR/state.ext4"
dd if=/dev/zero of="$BINARIES_DIR/state.ext4" bs=1M count=0 seek=16 2> /dev/null
E2FSPROGS_FAKE_TIME=${SOURCE_DATE_EPOCH:-0} "$HOST_DIR/sbin/mkfs.ext4" -q -F -L plastron-state \
	-O ^64bit,^orphan_file -U 6a1e7a5c-0a2c-4b6e-9a3c-617263737374 \
	-E hash_seed=6a1e7a5c-0a2c-4b6e-9a3c-617263737374 "$BINARIES_DIR/state.ext4"
# The kernel the boot partition carries, LZ4-compressed: 19 MB down to 10, read
# at 12 MB/s, and U-Boot unpacks it in tens of milliseconds (u-boot/patches,
# 0010). host-lz4 is built for the squashfs root.
"$HOST_DIR/bin/lz4" -9 -q -f "$BINARIES_DIR/Image" "$BINARIES_DIR/Image.lz4"
support/scripts/genimage.sh -c "$BOARD_DIR/genimage.cfg"

dd if="$BINARIES_DIR/sdcard.img" of="$BINARIES_DIR/arcs-bootloader.bin" \
	bs=512 skip=64 count=32704 status=none
(cd "$BINARIES_DIR" && sha256sum -c "$BOARD_DIR/bootloader/region.sha256") || {
	echo "sdcard.img: sectors 64-32767 differ from make arcs-bootloader's" >&2
	exit 1
}

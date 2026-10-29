#!/bin/sh
# Assemble out/sdcard.img from the kernel, device tree, extlinux.conf, root
# filesystem and ROCKNIX's released RK3566 bootloader (bootloader/), then
# check the bootloader landed on the card exactly as on ROCKNIX's: sectors
# 64 to 32767 of the image against the same sectors of theirs.
set -eu
BOARD_DIR=$(dirname "$0")

(cd "$BOARD_DIR/bootloader" && sha256sum -c --quiet SHA256SUMS)
cp "$BOARD_DIR/bootloader/idbloader.bin" "$BOARD_DIR/bootloader/uboot.itb" \
	"$BOARD_DIR/extlinux.conf" "$BINARIES_DIR/"
support/scripts/genimage.sh -c "$BOARD_DIR/genimage.cfg"

dd if="$BINARIES_DIR/sdcard.img" of="$BINARIES_DIR/arcs-bootloader-20260901.bin" \
	bs=512 skip=64 count=32704 status=none
(cd "$BINARIES_DIR" && sha256sum -c "$BOARD_DIR/bootloader/region.sha256") || {
	echo "sdcard.img: sectors 64-32767 differ from ROCKNIX 20260901's" >&2
	exit 1
}

#!/bin/sh
# Assemble out/sdcard.img from the kernel, device tree, extlinux.conf, root
# filesystem and the bootloader built here (bootloader/: make
# arcs-bootloader's idbloader.bin and uboot.itb, U-Boot and TF-A from source
# with Rockchip's DDR and miniloader blobs), then check it landed on the
# card exactly as built: sectors 64 to 32767 of the image against the
# region make arcs-bootloader wrote (bootloader/region.sha256).
set -eu
BOARD_DIR=$(dirname "$0")

(cd "$BOARD_DIR/bootloader" && sha256sum -c --quiet SHA256SUMS)
cp "$BOARD_DIR/bootloader/idbloader.bin" "$BOARD_DIR/bootloader/uboot.itb" \
	"$BOARD_DIR/extlinux.conf" "$BINARIES_DIR/"
# The state partition, empty, as the Brick's (board/brick/post-image.sh):
# ext4, 16 MB, for what changes and has to last (Bluetooth's pairings and
# headset volumes; init.d/bluetooth mounts it). The same bytes every build:
# a fixed UUID and hash seed, and the build's date, or 0 (1970) where the
# build doesn't set one (Buildroot sets SOURCE_DATE_EPOCH only for a
# reproducible build; the Brick's script has no set -u to notice)
rm -f "$BINARIES_DIR/state.ext4"
dd if=/dev/zero of="$BINARIES_DIR/state.ext4" bs=1M count=0 seek=16 2> /dev/null
E2FSPROGS_FAKE_TIME=${SOURCE_DATE_EPOCH:-0} "$HOST_DIR/sbin/mkfs.ext4" -q -F -L plastron-state \
	-O ^64bit,^orphan_file -U 6a1e7a5c-0a2c-4b6e-9a3c-617263737374 \
	-E hash_seed=6a1e7a5c-0a2c-4b6e-9a3c-617263737374 "$BINARIES_DIR/state.ext4"
support/scripts/genimage.sh -c "$BOARD_DIR/genimage.cfg"

dd if="$BINARIES_DIR/sdcard.img" of="$BINARIES_DIR/arcs-bootloader.bin" \
	bs=512 skip=64 count=32704 status=none
(cd "$BINARIES_DIR" && sha256sum -c "$BOARD_DIR/bootloader/region.sha256") || {
	echo "sdcard.img: sectors 64-32767 differ from make arcs-bootloader's" >&2
	exit 1
}

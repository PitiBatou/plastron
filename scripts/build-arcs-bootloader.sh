#!/bin/sh
# Builds the RG ARC-S's bootloader the way ROCKNIX 20260901 does for the RK3566
# (projects/ROCKNIX/devices/RK3566/packages/u-boot-Generic and
# bootloader/rkhelper): U-Boot v2026.01, its defconfig and patches, plus
# board/arcs/u-boot/arcs.config, Rockchip's prebuilt BL31 and DDR init from the
# rkbin commit it pins. Compiled with Buildroot's toolchain from the last
# make arcs, as the build container's own gcc is x86-64.
#
# Output in /work/arcs-bootloader: idbloader.img, u-boot.itb, region.bin (the
# card's sectors 64-32767 as they should be, for scripts/write-arcs-bootloader.sh)
# and arcs-boottime. With DIAG=1, the same with board/arcs/u-boot/diag's extra
# bootstage marks, in /work/arcs-bootloader-diag: for measuring, never shipped.
set -eu

UBOOT_VERSION=v2026.01
UBOOT_SHA256=03bb43c58d2343ee48dd191e0f181f0108425b179d84519add3a977071c3f654
RKBIN=74213af1e952c4683d2e35952507133b61394862
BL31=rk3568_bl31_v1.45.elf
BL31_SHA256=76634f10e535bbe981fb9132fd6815a71586cc1b96aae1159bec6797579e5b9f
DDR=rk3568_ddr_1056MHz_v1.23.bin
DDR_SHA256=20e4bb076847bd019fcdeb7bdc15bd249890f07ecc76e9937101f22e50950982

# What it says about itself, fixed, so the same sources always build the same
# bytes (2026-11-02)
UBOOT_EPOCH=1793577600
BOARD=/src/buildroot/board/arcs/u-boot
CROSS=/work/output-arcs/host/bin/aarch64-linux-
WORK=/work/arcs-bootloader${DIAG:+-diag}
SRC=$WORK/u-boot-$UBOOT_VERSION

[ -x "${CROSS}gcc" ] || { echo "no toolchain at $CROSS: run make arcs first" >&2; exit 1; }

fetch() {
	[ -f "/work/dl/$1" ] || wget -q -O "/work/dl/$1" "$2"
	echo "$3  /work/dl/$1" | sha256sum -c - >/dev/null
}
mkdir -p /work/dl "$WORK"
fetch "u-boot-$UBOOT_VERSION.tar.gz" \
	"https://github.com/u-boot/u-boot/archive/refs/tags/$UBOOT_VERSION.tar.gz" "$UBOOT_SHA256"
R=https://raw.githubusercontent.com/rockchip-linux/rkbin/$RKBIN/bin/rk35
fetch "$BL31" "$R/$BL31" "$BL31_SHA256"
fetch "$DDR" "$R/$DDR" "$DDR_SHA256"

rm -rf "$SRC"
mkdir -p "$SRC"
tar -C "$SRC" --strip-components=1 -xzf "/work/dl/u-boot-$UBOOT_VERSION.tar.gz"
cd "$SRC"
for p in "$BOARD"/patches/*.patch; do patch -p1 -s --batch < "$p"; done
cp -R "$BOARD"/sources/. .
[ -z "${DIAG:-}" ] || patch -p1 -s --batch < "$BOARD/diag/bootstage-marks.patch"

export CROSS_COMPILE=$CROSS ARCH=arm64 SOURCE_DATE_EPOCH=$UBOOT_EPOCH
make -s anbernic-rgxx3-rk3566_defconfig
scripts/kconfig/merge_config.sh -m .config "$BOARD/arcs.config" >/dev/null
make -s olddefconfig
make -s -j"$(nproc)" BL31="/work/dl/$BL31" ROCKCHIP_TPL="/work/dl/$DDR"

# The first stage and the rest as ROCKNIX's rkhelper makes and places them:
# DDR init and SPL at sector 64, U-Boot and BL31 at 8 MiB, zeros between and
# after, so nothing of what was on a card before stays behind
./tools/mkimage -n rk3568 -T rksd -d "/work/dl/$DDR:spl/u-boot-spl.bin" -C bzip2 "$WORK/idbloader.img" >/dev/null
cp u-boot.itb "$WORK/u-boot.itb"
dd if=/dev/zero of="$WORK/region.bin" bs=512 count=32704 status=none
dd if="$WORK/idbloader.img" of="$WORK/region.bin" bs=512 conv=notrunc status=none
dd if="$WORK/u-boot.itb" of="$WORK/region.bin" bs=512 seek=16320 conv=notrunc status=none

# The measure of it, run on the device (scripts/arcs-boottime.c)
"${CROSS}gcc" -O2 -static -o "$WORK/arcs-boottime" /src/scripts/arcs-boottime.c

grep -E '^CONFIG_(BOOTDELAY|BOOTSTAGE|BOOTSTAGE_FDT|BOOTSTAGE_RECORD_COUNT|OF_LIST|DEFAULT_DEVICE_TREE)=' .config
ls -l "$WORK/idbloader.img" "$WORK/u-boot.itb"
sha256sum "$WORK/region.bin"

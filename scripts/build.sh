#!/bin/sh
# Runs inside the build container. /src is this repository (read-only);
# /work is a Docker volume, because Buildroot needs a case-sensitive
# filesystem and the Mac's isn't.
set -eu

BUILDROOT_VERSION=2026.02.3
BUILDROOT=/work/buildroot-$BUILDROOT_VERSION
# FLAVOR=tortos (the default) is the base system with TortOS on top;
# FLAVOR=base is the base system alone. Separate outputs, so switching
# never leaves one's files in the other. FLAVOR=brick is the TrimUI Brick's
# system, its own defconfig with its own toolchain. FLAVOR=arcs is the
# Anbernic RG ARC-S's, TortOS on its base system (configs/arcs_defconfig and
# board/arcs/tortos.config).
FLAVOR=${FLAVOR:-tortos}
DEFCONFIG=px2_defconfig
case $FLAVOR in
tortos) OUTPUT=/work/output ;;
base) OUTPUT=/work/output-base ;;
brick) OUTPUT=/work/output-brick DEFCONFIG=brick_defconfig ;;
arcs) OUTPUT=/work/output-arcs DEFCONFIG=arcs_defconfig ;;
*) echo "unknown FLAVOR $FLAVOR" >&2; exit 1 ;;
esac
# A release builds in an empty output folder of its own (scripts/release.sh)
OUTPUT=${PLASTRON_OUTPUT:-$OUTPUT}

mkdir -p /work/dl
if [ ! -d "$BUILDROOT" ]; then
	tarball=/work/dl/buildroot-$BUILDROOT_VERSION.tar.xz
	[ -f "$tarball" ] || wget -q -O "$tarball" "https://buildroot.org/downloads/buildroot-$BUILDROOT_VERSION.tar.xz"
	tar -C /work -xf "$tarball"
fi

make -C "$BUILDROOT" O="$OUTPUT" BR2_EXTERNAL=/src/buildroot BR2_DL_DIR=/work/dl $DEFCONFIG
# TortOS on top: the Pixel 2's base system's fragment, or the ARC-S's own
case $FLAVOR in
tortos) FRAGMENT=/src/buildroot/board/tortos/tortos.config ;;
arcs) FRAGMENT=/src/buildroot/board/arcs/tortos.config ;;
*) FRAGMENT= ;;
esac
if [ -n "$FRAGMENT" ]; then
	"$BUILDROOT/support/kconfig/merge_config.sh" -m -O "$OUTPUT" \
		"$OUTPUT/.config" "$FRAGMENT" >/dev/null
	make -C "$OUTPUT" olddefconfig >/dev/null
fi
make -C "$OUTPUT" "$@"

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
# system, its own defconfig with its own toolchain.
# RikuGame: FLAVOR=arcs is the Anbernic RG ARC-S's, TortOS on its base system
# (configs/arcs_defconfig and board/arcs/tortos.config).
FLAVOR=${FLAVOR:-tortos}
DEFCONFIG=px2_defconfig
case $FLAVOR in
tortos) OUTPUT=/work/output ;;
base) OUTPUT=/work/output-base ;;
brick) OUTPUT=/work/output-brick DEFCONFIG=brick_defconfig ;;
arcs) OUTPUT=/work/output-arcs DEFCONFIG=arcs_defconfig ;;   # RikuGame
*) echo "unknown FLAVOR $FLAVOR" >&2; exit 1 ;;
esac
# A release builds in an empty output folder of its own (scripts/release.sh)
OUTPUT=${PLASTRON_OUTPUT:-$OUTPUT}

# RikuGame: Buildroot's tarball, checked against the SHA-256 in its release's signed
# hash list (buildroot.org/downloads/buildroot-$BUILDROOT_VERSION.tar.xz.sign),
# fetched to a .part name and kept only when it matches. Extracted into a
# .part folder and renamed into place once whole, with a mark inside: a
# download or extraction cut short is redone next time, never built from.
BUILDROOT_SHA256=5a59e7501b0b4ec52c41f4bfa79412320e0b37eae5f719605a258e8d0c6fc7fb
mkdir -p /work/dl
if [ ! -f "$BUILDROOT/.plastron-extracted" ]; then
	tarball=/work/dl/buildroot-$BUILDROOT_VERSION.tar.xz
	ok() { echo "$BUILDROOT_SHA256  $1" | sha256sum -c - > /dev/null 2>&1; }
	if ! ok "$tarball"; then
		rm -f "$tarball" "$tarball.part"
		wget -q -O "$tarball.part" "https://buildroot.org/downloads/buildroot-$BUILDROOT_VERSION.tar.xz"
		ok "$tarball.part" || { echo "buildroot-$BUILDROOT_VERSION.tar.xz: wrong SHA-256" >&2; rm -f "$tarball.part"; exit 1; }
		mv "$tarball.part" "$tarball"
	fi
	# A tree from before the mark is kept if every file's contents, size and
	# time match the tarball (owner and mode are the extracting user's; extra
	# files, such as an old dl/, don't count); else set aside as .bad
	if [ -d "$BUILDROOT" ] && ! tar -C /work -df "$tarball" 2>&1 |
		grep -vqE ': (Mode|Uid|Gid) differs$'; then
		touch "$BUILDROOT/.plastron-extracted"
	else
		if [ -d "$BUILDROOT" ]; then
			echo "$BUILDROOT doesn't match its tarball: moved to $BUILDROOT.bad" >&2
			rm -rf "$BUILDROOT.bad"
			mv "$BUILDROOT" "$BUILDROOT.bad"
		fi
		rm -rf "$BUILDROOT.part"
		mkdir "$BUILDROOT.part"
		tar -C "$BUILDROOT.part" --strip-components=1 -xf "$tarball"
		touch "$BUILDROOT.part/.plastron-extracted"
		mv "$BUILDROOT.part" "$BUILDROOT"
	fi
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
# RikuGame: an ARC-S release leaves the bring-up tools out
if [ "$FLAVOR" = arcs ] && [ "${PLASTRON_RELEASE:-0}" = 1 ]; then
	"$BUILDROOT/support/kconfig/merge_config.sh" -m -O "$OUTPUT" \
		"$OUTPUT/.config" /src/buildroot/board/arcs/release.config >/dev/null
	make -C "$OUTPUT" olddefconfig >/dev/null
fi
make -C "$OUTPUT" "$@"

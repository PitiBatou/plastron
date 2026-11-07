#!/bin/sh
# Install the developer's SSH public key, if local/authorized_keys exists.
# local/ is gitignored, so the key never lands in the repository. As on the
# Pixel 2 (board/px2/post-build.sh), without the TortOS parts, which come in
# phase 2.
set -eu
KEYS=$BR2_EXTERNAL_PX2_PATH/../local/authorized_keys

if [ -f "$KEYS" ]; then
	install -d -m 700 "$TARGET_DIR/root/.ssh"
	install -m 600 "$KEYS" "$TARGET_DIR/root/.ssh/authorized_keys"
fi

# Finder leaves .DS_Store files in the overlay folders on a Mac
find "$TARGET_DIR" -name .DS_Store -delete

# The data partition's mount point, made here as on the Pixel 2: nothing can
# be made on the read-only root at boot, and datapart's mkdir would fail,
# leaving the partition unmounted
mkdir -p "$TARGET_DIR/mnt/SDCARD"
# And card 2's, and card 1's view under card 2's folders (datapart)
mkdir -p "$TARGET_DIR/mnt/SDCARD2" "$TARGET_DIR/mnt/.card1"

# Bluetooth's lasting state, on the plastron-state partition that
# init.d/bluetooth mounts at /var/lib/state, as the root is read-only, as on
# the Brick (board/brick/post-build.sh): the pairings and the headsets'
# volumes. Everything else that changes at run time is in the RAM
# filesystems (/var/run, /var/log, /var/lib/dbus)
mkdir -p "${TARGET_DIR:?}/var/lib/state"
# The system logger, dbus and bluetoothd only while Bluetooth is on: started
# and stopped by /etc/init.d/bluetooth, as on the Brick, not at every boot by
# the start scripts Buildroot's packages install (the Brick runs none of the
# S scripts; the ARC-S runs rcS for its own, so these would start a second
# dbus and bluetoothd, with Bluetooth off)
rm -f "${TARGET_DIR:?}/etc/init.d/S01syslogd" \
	"${TARGET_DIR:?}/etc/init.d/S30dbus-daemon" "${TARGET_DIR:?}/etc/init.d/S40bluetoothd"
rm -rf "${TARGET_DIR:?}/var/lib/bluetooth" "${TARGET_DIR:?}/var/lib/bluealsa"
ln -s state/bluetooth "$TARGET_DIR/var/lib/bluetooth"
ln -s state/bluealsa "$TARGET_DIR/var/lib/bluealsa"
# And what they point at, empty, so a package rebuilt later installs through
# the links: BlueZ's install makes /var/lib/bluetooth, and through a dangling
# link it failed (2026-11-07, its HID plugin). Hidden on the device by the
# state partition, mounted over /var/lib/state
mkdir -p "$TARGET_DIR/var/lib/state/bluetooth" "$TARGET_DIR/var/lib/state/bluealsa"

# TortOS's version, as a number, into its init script, as on the Pixel 2
# (board/px2/post-build.sh): a boot compares the card's against it without
# reading the image's VERSION file, worked out by the init script's own
# version_of, so the two can't disagree.
INIT=$TARGET_DIR/etc/init.d/tortos
SEED_VERSION=$TARGET_DIR/usr/share/tortos/card/TortOS/VERSION
if [ -f "$INIT" ] && [ -f "$SEED_VERSION" ]; then
	eval "$(sed -n '/^version_of()/,/^}/p' "$INIT")"
	version_of "$SEED_VERSION" && sed -i "s/^SEED_V=.*/SEED_V=$v/" "$INIT"
	grep "^SEED_V=" "$INIT"
fi

# This build's TortOS, as a hash of the image's TortOS/ folder (every file,
# by name and content), into TortOS/BUILD, which goes onto the card with it,
# and into /etc/init.d/tortos-stamp with the version, which a boot compares
# with the card's: a rebuild with the same version is copied over too
# (tortos-overlay/etc/init.d/tortos-stamp)
STAMP=$TARGET_DIR/etc/init.d/tortos-stamp
SEED_TORTOS=$TARGET_DIR/usr/share/tortos/card/TortOS
# The shipped Filters (Sharp, Scanlines, LCD Grid, Modern), which launch.sh puts where shaders live
if [ -d "$SEED_TORTOS" ]; then
	mkdir -p "$SEED_TORTOS/looks"
	cp "$BR2_EXTERNAL_PX2_PATH/board/arcs/looks/"*.glsl "$SEED_TORTOS/looks/"
fi
if [ -f "$STAMP" ] && [ -f "$SEED_VERSION" ]; then
	rm -f "$SEED_TORTOS/BUILD"
	b=$(cd "$SEED_TORTOS" && find . -type f -print0 | LC_ALL=C sort -z |
		xargs -0 sha256sum | sha256sum | cut -c1-16)
	echo "$b" > "$SEED_TORTOS/BUILD"
	sed -i -e "s/^BUILD=.*/BUILD=$b/" -e "s/^VERSION=.*/VERSION=$(cat "$SEED_VERSION")/" "$STAMP"
	grep -E "^(BUILD|VERSION)=" "$STAMP"
fi

# The licenses, on the card where a player can find them, as on the Pixel 2:
# a Licenses folder beside TortOS's, which the first boot and every TortOS
# update copy onto the card with it. plastron's notice, Diatom's and TortOS's;
# the ARC-S has no package list of its own yet (the Pixel 2's
# third-party-packages.md)
SEED_CARD=$TARGET_DIR/usr/share/tortos/card
if [ -d "$SEED_CARD" ]; then
	# The overlays, a folder beside TortOS's like Licenses, so the same copy
	# brings them. In THIRD-PARTY.md: none states a license.
	rm -rf "$SEED_CARD/Overlays"
	cp -R "$BR2_EXTERNAL_PX2_PATH/board/arcs/overlays" "$SEED_CARD/Overlays"
	L=$SEED_CARD/Licenses
	mkdir -p "$L"
	cp "$BR2_EXTERNAL_PX2_PATH/../THIRD-PARTY.md" "$L/plastron.md"
	[ -f /diatom/THIRD-PARTY.md ] && cp /diatom/THIRD-PARTY.md "$L/Diatom.md"
	[ -f "$SEED_CARD/TortOS/THIRD-PARTY-LICENSES.md" ] && cp "$SEED_CARD/TortOS/THIRD-PARTY-LICENSES.md" "$L/TortOS.md"
	# Realtek's license for the Wi-Fi firmware the kernel carries, whose
	# redistribution must reproduce its notice (THIRD-PARTY.md)
	for f in "$BUILD_DIR"/linux-firmware-*/LICENCE.rtlwifi_firmware.txt; do
		[ -f "$f" ] && cp "$f" "$L/Realtek-rtlwifi-firmware.txt"
	done
	ls "$L"
fi

# The ALSA config as alsa-lib will read it, parsed here by alsa-lib (the build
# host's, docker/Dockerfile's libasound2-dev): a file it rejects makes it drop
# the whole configuration on the device, and every program loses its sound,
# speaker and headphones too (pcm.hdmi clashing with alsa.conf's own hdmi
# alias did, 2026-11-01). The PCMs TortOS and Diatom name must be defined
# here, not left to alsa-lib's aliases. A failure stops the build.
CHECK=$BUILD_DIR/alsa-conf-check
cc -O2 -Wall -o "$CHECK" "$BR2_EXTERNAL_PX2_PATH/../scripts/alsa-conf-check.c" -lasound
"$CHECK" "$TARGET_DIR/usr/share/alsa/alsa.conf" \
	-p default -p mixed -p hdmi -p hdmivolume -p hdmimixed \
	"$TARGET_DIR/etc/asound.conf"

#!/bin/sh
# local/authorized_keys goes in when present; the developer key is gitignored.
# A release build (PLASTRON_RELEASE=1, set by scripts/release.sh) takes it out
# instead, as on the Pixel 2: with no key nobody can log in, so dropbear isn't
# started either, and batlog, a battery log for development, is left out.
set -eu
KEYS=$BR2_EXTERNAL_PX2_PATH/../local/authorized_keys

if [ "${PLASTRON_RELEASE:-0}" = 1 ]; then
	rm -rf "$TARGET_DIR/root/.ssh"
	rm -f "$TARGET_DIR/etc/init.d/S50dropbear" \
		"$TARGET_DIR/etc/init.d/S50batlog" "$TARGET_DIR/usr/sbin/batlog"
elif [ -f "$KEYS" ]; then
	install -d -m 700 "$TARGET_DIR/root/.ssh"
	install -m 600 "$KEYS" "$TARGET_DIR/root/.ssh/authorized_keys"
fi

# Finder leaves .DS_Store files in the overlay folders on a Mac
find "$TARGET_DIR" -name .DS_Store -delete

# The data mount point is made in the image; the read-only root cannot make it
# at boot.
mkdir -p "$TARGET_DIR/mnt/SDCARD"
# And card 2's, and card 1's view under card 2's folders (datapart)
mkdir -p "$TARGET_DIR/mnt/SDCARD2" "$TARGET_DIR/mnt/.card1"

# Bluetooth bonds and headset volumes live on the persistent state partition;
# other runtime state stays in RAM.
mkdir -p "${TARGET_DIR:?}/var/lib/state"
# The packages' auto-start scripts for logging, dbus and Bluetooth are off;
# /etc/init.d/bluetooth owns their lifecycle.
rm -f "${TARGET_DIR:?}/etc/init.d/S01syslogd" \
	"${TARGET_DIR:?}/etc/init.d/S30dbus-daemon" "${TARGET_DIR:?}/etc/init.d/S40bluetoothd"
rm -rf "${TARGET_DIR:?}/var/lib/bluetooth" "${TARGET_DIR:?}/var/lib/bluealsa"
ln -s state/bluetooth "$TARGET_DIR/var/lib/bluetooth"
ln -s state/bluealsa "$TARGET_DIR/var/lib/bluealsa"
# Symlink targets exist so later package installs can follow them; the
# mounted state partition hides these placeholders at runtime.
mkdir -p "$TARGET_DIR/var/lib/state/bluetooth" "$TARGET_DIR/var/lib/state/bluealsa"

# The TortOS version, embedded with the init script's own parser, so build-time
# and boot-time comparisons agree.
INIT=$TARGET_DIR/etc/init.d/tortos
SEED_VERSION=$TARGET_DIR/usr/share/tortos/card/TortOS/VERSION
if [ -f "$INIT" ] && [ -f "$SEED_VERSION" ]; then
	eval "$(sed -n '/^version_of()/,/^}/p' "$INIT")"
	version_of "$SEED_VERSION" && sed -i "s/^SEED_V=.*/SEED_V=$v/" "$INIT"
	grep "^SEED_V=" "$INIT"
fi

# Hash payload filenames/content into TortOS/BUILD and embed the hash/version
# in tortos-stamp so same-version rebuilds reach the card.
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
# update copy onto the card with it. plastron's notice, Diatom's and TortOS's,
# and the image's package list (third-party-packages.md, made by make
# third-party-arcs from a release build)
SEED_CARD=$TARGET_DIR/usr/share/tortos/card
if [ -d "$SEED_CARD" ]; then
	# The overlays, a folder beside TortOS's like Licenses, so the same copy
	# brings them. In THIRD-PARTY.md: none states a license.
	rm -rf "$SEED_CARD/Overlays"
	cp -R "$BR2_EXTERNAL_PX2_PATH/board/arcs/overlays" "$SEED_CARD/Overlays"
	L=$SEED_CARD/Licenses
	mkdir -p "$L"
	cp "$BR2_EXTERNAL_PX2_PATH/../THIRD-PARTY.md" "$L/plastron.md"
	P=$BR2_EXTERNAL_PX2_PATH/board/arcs/third-party-packages.md
	[ -f "$P" ] && cp "$P" "$L/plastron-packages.md"
	[ -f /diatom/THIRD-PARTY.md ] && cp /diatom/THIRD-PARTY.md "$L/Diatom.md"
	[ -f "$SEED_CARD/TortOS/THIRD-PARTY-LICENSES.md" ] && cp "$SEED_CARD/TortOS/THIRD-PARTY-LICENSES.md" "$L/TortOS.md"
	# Realtek's license for the Wi-Fi firmware the kernel carries, whose
	# redistribution must reproduce its notice (THIRD-PARTY.md)
	for f in "$BUILD_DIR"/linux-firmware-*/LICENCE.rtlwifi_firmware.txt; do
		[ -f "$f" ] && cp "$f" "$L/Realtek-rtlwifi-firmware.txt"
	done
	ls "$L"
	# The whole payload's size on the card, in its 32 KB clusters, for
	# tortos-stamp's look at the card's room
	if [ -f "$STAMP" ]; then
		kb=$(find "$SEED_CARD" -type f -printf '%s\n' |
			awk '{ s += int(($1 + 32767) / 32768) * 32 } END { print s + 0 }')
		sed -i "s/^SIZE_KB=.*/SIZE_KB=$kb/" "$STAMP"
		grep "^SIZE_KB=" "$STAMP"
	fi
fi

# The ALSA configuration is checked with host alsa-lib, every named PCM
# required. A parse or alias conflict, which would silence the device, fails
# the build.
CHECK=$BUILD_DIR/alsa-conf-check
cc -O2 -Wall -o "$CHECK" "$BR2_EXTERNAL_PX2_PATH/../scripts/alsa-conf-check.c" -lasound
"$CHECK" "$TARGET_DIR/usr/share/alsa/alsa.conf" \
	-p default -p mixed -p hdmi -p hdmivolume -p hdmimixed \
	"$TARGET_DIR/etc/asound.conf"

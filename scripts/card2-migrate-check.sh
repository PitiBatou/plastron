#!/bin/sh
# Checks the ARC-S's card2-migrate (board/arcs/rootfs-overlay/usr/sbin) on
# the host, with folders for the two cards and stand-ins for card2-libmerge
# and pidof: names kept whole (spaces at either end, a line break), an empty
# folder, a folder that can't be read whole (nothing of it copied), a copy
# that fails, and library.db merged, never copied. Run as an ordinary user:
# root reads a folder without permissions. No card.
set -u
M=$(cd "$(dirname "$0")/.." && pwd)/buildroot/board/arcs/rootfs-overlay/usr/sbin/card2-migrate
T=$(mktemp -d)
trap 'chmod -R u+rwx "$T"; rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; sed 's/^/     /' "$T/log"; fails=$((fails + 1)); }

mkdir -p "$T/bin"
printf '#!/bin/sh\necho "  (card2-libmerge $*)"\n' > "$T/bin/card2-libmerge"
printf '#!/bin/sh\nexit 1\n' > "$T/bin/pidof"
chmod +x "$T/bin/"*
cat > "$T/env.sh" <<EOF
CARD1=$T/c1 CARD2=$T/c2 MOUNT=$T/m MOUNTS=$T/mounts
EOF
printf 'x %s/c2 exfat\nx %s/c1 exfat\n' "$T" "$T" > "$T/mounts"
run() {
	PATH="$T/bin:$PATH" TMPDIR="$T" CARD2_CONF="${M%/usr/sbin/*}/etc/arcs-card2.conf" \
		CARD2_MIGRATE_TEST="$T/env.sh" sh "$M" "$@" > "$T/log" 2>&1
}
fresh() {
	chmod -R u+rwx "$T/c1" "$T/c2" 2> /dev/null
	rm -rf "$T/c1" "$T/c2"
	mkdir -p "$T/c1" "$T/c2" "$T/m"
}

# Names with spaces at either end, and inside
fresh
mkdir -p "$T/c1/Roms/GB"
for n in " lead.gb" "trail.gb " "two  spaces.gb"; do echo "$n" > "$T/c1/Roms/GB/$n"; done
run Roms && grep -q "would copy 3" "$T/log" && [ -z "$(command ls -A "$T/c2")" ] &&
	ok "dry run: three names listed, nothing written" || bad "dry run"
if run --copy Roms && [ -f "$T/c2/Roms/GB/ lead.gb" ] && [ -f "$T/c2/Roms/GB/trail.gb " ] &&
	[ -f "$T/c2/Roms/GB/two  spaces.gb" ] && [ "$(command ls "$T/c2/Roms/GB" | wc -l)" -eq 3 ]; then
	ok "spaces at either end of a name kept"
else bad "spaces in names"; fi
run --copy Roms && grep -q "already on card 2 3" "$T/log" && ok "run again: all already there" ||
	bad "run again"

# An empty folder
fresh
mkdir -p "$T/c1/Bios"
run --copy Bios && grep -q "copied 0" "$T/log" && ok "an empty folder: nothing to copy, success" ||
	bad "an empty folder"

# A folder that can't be read whole: nothing of it copied, failure
fresh
mkdir -p "$T/c1/Saves/GBA" "$T/c1/Saves/locked"
echo s > "$T/c1/Saves/GBA/game.srm"
echo s > "$T/c1/Saves/locked/other.srm"
chmod 000 "$T/c1/Saves/locked"
if ! run --copy Saves && [ ! -e "$T/c2/Saves/GBA/game.srm" ] && grep -q "couldn't be read whole" "$T/log"; then
	ok "an unreadable folder inside: nothing copied, failure reported"
else bad "an unreadable folder inside"; fi

# A line break in a name: left on card 1, the rest copied, failure
fresh
mkdir -p "$T/c1/Music"
echo a > "$T/c1/Music/fine.mp3"
echo b > "$T/c1/Music/line
break.mp3"
if ! run --copy Music && [ -f "$T/c2/Music/fine.mp3" ] && [ ! -e "$T/c2/Music/line" ] &&
	[ ! -e "$T/c2/Music/break.mp3" ] && grep -q "line break in the name" "$T/log"; then
	ok "a line break in a name: not split, reported, the rest copied"
else bad "a line break in a name"; fi

# A copy that fails: reported, nothing half-written left
fresh
mkdir -p "$T/c1/Overlays/GB" "$T/c2/Overlays/GB"
echo o > "$T/c1/Overlays/GB/o.png"
chmod 555 "$T/c2/Overlays/GB"
if ! run --copy Overlays && grep -q "FAILED: Overlays/GB/o.png" "$T/log" &&
	[ -z "$(command ls -A "$T/c2/Overlays/GB")" ]; then
	ok "a copy that fails: reported, no temporary file left"
else bad "a copy that fails"; fi

# library.db merged, never copied as files
fresh
mkdir -p "$T/c1/.userdata/shared/.tortos"
for x in "" -wal -shm; do echo l > "$T/c1/.userdata/shared/.tortos/library.db$x"; done
echo k > "$T/c1/.userdata/shared/.tortos/keep.txt"
if run --copy .userdata/shared && grep -q "(card2-libmerge --write" "$T/log" &&
	[ -f "$T/c2/.userdata/shared/.tortos/keep.txt" ] &&
	[ ! -e "$T/c2/.userdata/shared/.tortos/library.db" ] && [ ! -e "$T/c2/.userdata/shared/.tortos/library.db-wal" ]; then
	ok "library.db merged, not copied; the folder's other files copied"
else bad "library.db"; fi

sh -n "$M" || { echo "FAIL syntax"; fails=$((fails + 1)); }
if [ $fails -ne 0 ]; then echo "$fails card2-migrate check(s) failed"; exit 1; fi
echo "ok: card2-migrate lists whole or not at all, and keeps names"

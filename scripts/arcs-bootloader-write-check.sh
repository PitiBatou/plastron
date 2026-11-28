#!/bin/sh
# Tests scripts/arcs-bootloader-write.sh on the host, with a file for the
# card and a stand-in for its sysfs partitions: a region written and read
# back with the old one saved, and nothing written when the file is damaged,
# the wrong size, missing, already there, when a partition starts inside the
# area, or when the backup can't be saved or the card can't be written. GNU
# dd stands in for BusyBox's here; the script's flags are in both.
set -u
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
W=scripts/arcs-bootloader-write.sh
BYTES=$((32704 * 512))
fails=0

# The region on the stand-in card
region() { dd if="$T/card" bs=512 skip=64 count=32704 status=none | sha256sum | cut -d' ' -f1; }

# A card of 32768 + 64 sectors: an old region, then the first partition
setup() {
	rm -rf "$T/sys" "$T/backups"
	head -c $((32768 * 512 + 32768)) /dev/zero > "$T/card"
	head -c $BYTES /dev/urandom > "$T/old"
	dd if="$T/old" of="$T/card" bs=512 seek=64 conv=notrunc status=none
	mkdir -p "$T/sys/p1"
	echo "${1:-32768}" > "$T/sys/p1/start"
	old=$(region)
}
run() { CARD=$T/card SYS=$T/sys DIRECT= DROP=/dev/null sh $W "$@" "$T/backups" > /dev/null 2>&1; }
t() {
	if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi
}

head -c $BYTES /dev/urandom > "$T/new"
new=$(sha256sum < "$T/new" | cut -d' ' -f1)

setup
run "$T/new" "$new"
t "written and read back, the old region saved" \
	'[ $? -eq 0 ] && [ "$(region)" = "$new" ] && cmp -s "$T/backups/region-$old.bin" "$T/old"'
run "$T/new" "$new"
t "already there: nothing to do" '[ $? -eq 0 ] && [ "$(region)" = "$new" ]'

setup
run "$T/new" 0000
t "a damaged file: nothing written" '[ $? -ne 0 ] && [ "$(region)" = "$old" ]'

setup
head -c 4096 /dev/urandom > "$T/short"
run "$T/short" "$(sha256sum < "$T/short" | cut -d' ' -f1)"
t "the wrong size: nothing written" '[ $? -ne 0 ] && [ "$(region)" = "$old" ]'

setup 2048
run "$T/new" "$new"
t "a partition inside the area: nothing written" '[ $? -ne 0 ] && [ "$(region)" = "$old" ]'

setup
rm -rf "$T/sys/p1"
run "$T/new" "$new"
t "no partitions: nothing written" '[ $? -ne 0 ] && [ "$(region)" = "$old" ]'

# Past the input checks: no folder for the backup, a card that can't be
# written, no file
setup
mkdir "$T/ro"; chmod 555 "$T/ro"
CARD=$T/card SYS=$T/sys DIRECT= DROP=/dev/null sh $W "$T/new" "$new" "$T/ro/backups" > /dev/null 2>&1
t "no folder for the backup: nothing written" '[ $? -ne 0 ] && [ "$(region)" = "$old" ]'
chmod 755 "$T/ro"; rmdir "$T/ro"

setup
chmod 444 "$T/card"
run "$T/new" "$new"
t "the write fails: said, the old region saved" \
	'[ $? -ne 0 ] && [ "$(region)" = "$old" ] && cmp -s "$T/backups/region-$old.bin" "$T/old"'
chmod 644 "$T/card"

setup
run "$T/none" "$new"
t "no file: nothing written" '[ $? -ne 0 ] && [ "$(region)" = "$old" ]'

[ $fails -eq 0 ] && echo "ok: arcs-bootloader-write writes only a checked region, the old one saved" || exit 1

#!/bin/sh
# The device's half of scripts/deploy-arcs-bootloader.sh: run on the RG
# ARC-S, it writes a bootloader region (sectors 64-32767, before the first
# partition) to the card it booted from, so a bootloader can be tried without
# taking the card out. scripts/arcs-bootloader-write-check.sh tests it on the
# host.
#
#   arcs-bootloader-write.sh FILE SHA256 BACKUP_DIR
#
# FILE is checked by size and SHA-256, the area by every partition's start;
# the region on the card is saved to BACKUP_DIR first and read back from the
# backup, then FILE is written with direct I/O and read back the same way.
# A bootloader that doesn't boot needs the card in a PC: the backup goes back
# with scripts/write-arcs-bootloader.sh. CARD, SYS, DIRECT and DROP are for the
# check, whose stand-in card is a file where direct I/O may not work.
set -u
CARD=${CARD:-/dev/mmcblk1}
SYS=${SYS:-/sys/block/mmcblk1}
DIRECT=${DIRECT-,direct}
DROP=${DROP:-/proc/sys/vm/drop_caches}
FIRST=64
COUNT=32704
BYTES=$((COUNT * 512))

say() { echo "arcs-bootloader-write: $*" >&2; }

# The region's SHA-256, read past the page cache
region_sum() {
	dd if="$CARD" bs=1048576 skip=$((FIRST * 512)) count=$BYTES \
		iflag=skip_bytes,count_bytes$DIRECT status=none | sha256sum | cut -d' ' -f1
}

file=${1:-} want=${2:-} backups=${3:-}
[ -n "$backups" ] || { say "usage: FILE SHA256 BACKUP_DIR"; exit 2; }
[ -b "$CARD" ] || [ -f "$CARD" ] || { say "no $CARD"; exit 1; }
n=0
for p in "$SYS"/*/start; do
	[ -e "$p" ] || continue
	n=$((n + 1))
	[ "$(cat "$p")" -ge $((FIRST + COUNT)) ] || { say "a partition starts inside the bootloader area ($p)"; exit 1; }
done
[ $n -gt 0 ] || { say "no partitions on $CARD: not the boot card"; exit 1; }
[ "$(wc -c < "$file")" -eq $BYTES ] || { say "$file isn't the area's size ($BYTES bytes)"; exit 1; }
[ "$(sha256sum < "$file" | cut -d' ' -f1)" = "$want" ] || { say "$file didn't arrive whole: nothing written"; exit 1; }

now=$(region_sum)
echo "On the card now: $now"
echo "Will write:      $want"
[ "$now" != "$want" ] || { echo "Already on the card; nothing to do."; exit 0; }

mkdir -p "$backups" || { say "no folder for the backup ($backups); nothing written"; exit 1; }
backup=$backups/region-$now.bin
dd if="$CARD" bs=1048576 skip=$((FIRST * 512)) count=$BYTES \
	iflag=skip_bytes,count_bytes$DIRECT status=none > "$backup.new" &&
	sync && mv -f "$backup.new" "$backup" && sync || { say "the backup wasn't saved; nothing written"; exit 1; }
# Read back from card 1, not from the cache
echo 3 2> /dev/null > "$DROP"
[ "$(sha256sum < "$backup" | cut -d' ' -f1)" = "$now" ] || { say "the backup doesn't match the card; nothing written"; exit 1; }
echo "Saved what was there: $backup"

trap '' HUP PIPE
dd if="$file" of="$CARD" bs=1048576 seek=$((FIRST * 512)) \
	oflag=seek_bytes$DIRECT conv=notrunc,fsync status=none || { say "the write failed: put back $backup"; exit 1; }
got=$(region_sum)
[ "$got" = "$want" ] || { say "the card doesn't read back as $file: put back $backup"; exit 1; }
echo "Written and read back: $got. Reboot to try it."

#!/bin/sh
# Writes only the bootloader area of an RG ARC-S card, on the PC, with the card
# in a reader: sectors 64-32767, between the GPT and the first partition. The
# partition table and the partitions aren't touched. What was there is saved
# first, so it can be put back with this same script:
#
#   sh scripts/write-arcs-bootloader.sh /dev/sdX [FILE]
#
# FILE is out/arcs-bootloader.bin (make arcs-bootloader) unless named: a
# backup from out/arcs-bootloader-backups, or
# ~/Developer/rocknix-img/arcs-bootloader-20260901.bin for ROCKNIX's. It must be
# the area's exact size. As in update-arcs-card.sh, it checks the card is one of
# ours by the partition UUIDs and the boot partition's label, and refuses
# otherwise, or if anything on it is mounted. But every ARC-S card has those
# UUIDs, so it can't tell a spare from the main card, and the serial lsblk gives
# is the USB reader's, the same for every card: go by the size it shows. The
# writing needs root: it asks for it with sudo.
set -eu
cd "$(dirname "$0")/.."

CARD=${1:-}
FILE=${2:-out/arcs-bootloader.bin}
BACKUPS=out/arcs-bootloader-backups
FIRST=64
COUNT=32704
ROCKNIX_SHA256=f6c169f5b879bde38b433a6b9a6ac34a349120e435d6ccf7cf908eb2cde940d9

die() {
	echo "write-arcs-bootloader: $*" >&2
	exit 1
}

[ -n "$CARD" ] || die "usage: sh scripts/write-arcs-bootloader.sh /dev/sdX [FILE]"
# Ours, or nothing is written (scripts/arcs-card-layout.sh)
. scripts/arcs-card-layout.sh
arcs_card_check "$CARD"

# The area is clear of every partition
for p in "/sys/class/block/${CARD##*/}"/*/start; do
	[ "$(cat "$p")" -ge $((FIRST + COUNT)) ] || die "a partition starts inside the bootloader area ($p)"
done

[ -f "$FILE" ] || die "no $FILE (make arcs-bootloader)"
[ "$(stat -c %s "$FILE")" -eq $((COUNT * 512)) ] ||
	die "$FILE isn't the area's size ($((COUNT * 512)) bytes)"
want=$(sha256sum < "$FILE" | cut -d' ' -f1)

size=$(lsblk -dno SIZE "$CARD" | tr -d ' ')
now=$(sudo dd if="$CARD" bs=512 skip=$FIRST count=$COUNT status=none | sha256sum | cut -d' ' -f1)
[ "$now" = $ROCKNIX_SHA256 ] && on_card="ROCKNIX 20260901's" || on_card="not ROCKNIX's"

echo "Card: $CARD, size $size (is that the card you mean?)"
lsblk -o NAME,SIZE,LABEL,PARTUUID "$CARD"
echo
echo "On the card now: $now ($on_card)"
echo "Will write:      $want ($FILE)"
[ "$now" != "$want" ] || { echo "Already on the card; nothing to do."; exit 0; }
printf 'Type yes to write sectors %d-%d of this card: ' $FIRST $((FIRST + COUNT - 1))
read -r answer
[ "$answer" = yes ] || die "nothing written"

mkdir -p "$BACKUPS"
backup=$BACKUPS/$size-$(date +%Y%m%d-%H%M%S).bin
sudo dd if="$CARD" bs=512 skip=$FIRST count=$COUNT status=none > "$backup"
[ "$(sha256sum < "$backup" | cut -d' ' -f1)" = "$now" ] || die "the backup doesn't match the card; nothing written"
echo "Saved what was there: $backup"

sudo dd if="$FILE" of="$CARD" bs=512 seek=$FIRST count=$COUNT conv=notrunc,fsync status=none
sudo blockdev --flushbufs "$CARD"
got=$(sudo dd if="$CARD" bs=512 skip=$FIRST count=$COUNT status=none iflag=direct | sha256sum | cut -d' ' -f1)
[ "$got" = "$want" ] || die "the card doesn't read back as $FILE; put back $backup"
echo "Written and read back: $got. The card can come out."

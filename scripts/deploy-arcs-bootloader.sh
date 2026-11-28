#!/bin/sh
# Writes an ARC-S bootloader region over ssh arcs, without taking the card
# out: for trying bootloaders on the device.
#
#   sh scripts/deploy-arcs-bootloader.sh [FILE]
#
# FILE is out/arcs-bootloader.bin by default (make arcs-bootloader, or
# out/arcs-bootloader-diag.bin from make arcs-bootloader-diag). It goes to the
# device's RAM with scripts/arcs-bootloader-write.sh, which checks it, saves
# the card's current region on card 1 (.userdata/arcs/bootloader-backups) and
# writes it. It prints the reboot command and never reboots by itself. A
# bootloader that doesn't boot needs the card in a PC and
# scripts/write-arcs-bootloader.sh with the saved region.
set -eu
cd "$(dirname "$0")/.."
FILE=${1:-out/arcs-bootloader.bin}
HOST=${ARCS_HOST:-arcs}
# Card 1 with or without card 2: .userdata/arcs is never one of card 2's
# folders (/etc/arcs-card2.conf)
BACKUPS=/mnt/SDCARD/.userdata/arcs/bootloader-backups

die() {
	echo "deploy-arcs-bootloader: $*" >&2
	exit 1
}

[ -s "$FILE" ] || die "no $FILE: build first (make arcs-bootloader)"
sum=$(sha256sum < "$FILE" | cut -d' ' -f1)
echo "$FILE $sum"
ssh "$HOST" "cat > /tmp/arcs-bootloader-write.sh" < scripts/arcs-bootloader-write.sh ||
	die "couldn't reach $HOST: nothing changed"
ssh "$HOST" "cat > /tmp/arcs-bootloader.bin" < "$FILE" || die "$FILE didn't arrive: nothing changed"
ssh "$HOST" "sh /tmp/arcs-bootloader-write.sh /tmp/arcs-bootloader.bin $sum $BACKUPS; rc=\$?; rm -f /tmp/arcs-bootloader.bin; exit \$rc" ||
	die "not written, or not as asked: see above"
echo "To boot it: ssh $HOST reboot (or power off and on)"

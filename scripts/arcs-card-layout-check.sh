#!/bin/sh
# Checks scripts/arcs-card-layout.sh on the host: its UUIDs and label are
# board/arcs/genimage.cfg's, and arcs_card_check refuses a card that isn't an
# ARC-S's or has something mounted, with lsblk standing in (no card read).
set -u
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
G=buildroot/board/arcs/genimage.cfg
. scripts/arcs-card-layout.sh

if grep -q "partition-uuid = \"$ARCS_BOOT_UUID\"" $G && grep -q "partition-uuid = \"$ARCS_ROOT_UUID\"" $G &&
	grep -q "label = \"$ARCS_BOOT_LABEL\"" $G &&
	[ "$(grep -c 'partition-uuid = ' $G)" -eq 2 ]; then
	echo "ok   the card's UUIDs and label are genimage.cfg's"
else echo "FAIL arcs-card-layout.sh doesn't match $G"; fails=$((fails + 1)); fi

# Any block device on this PC stands for the card: lsblk answers for it
dev=
for d in /dev/loop0 /dev/sda /dev/nvme0n1 /dev/vda /dev/mmcblk0; do [ -b $d ] && { dev=$d; break; }; done
if [ -z "$dev" ]; then echo "skip arcs_card_check: no block device to stand in"; else
mkdir -p "$T/bin"
cat > "$T/bin/lsblk" <<EOF
#!/bin/sh
for a; do last=\$a; done
case "\$*" in
*PARTUUID*) case \$last in *1) echo "\${BOOT:-$ARCS_BOOT_UUID}" ;; *2) echo "\${ROOT:-$ARCS_ROOT_UUID}" ;; esac ;;
*LABEL*) echo "\${LABEL:-$ARCS_BOOT_LABEL}" ;;
*MOUNTPOINTS*) [ -n "\${LSBLK_FAILS:-}" ] && exit 32; printf '%s\n' "\${MOUNTED:-}" ;;
esac
EOF
chmod +x "$T/bin/lsblk"
t() {
	name=$1 want=$2
	shift 2
	(export PATH="$T/bin:$PATH" "$@"; die() { exit 1; }; arcs_card_check "$dev") > /dev/null 2>&1
	rc=$?
	{ [ $want = pass ] && [ $rc -eq 0 ]; } || { [ $want = refuse ] && [ $rc -ne 0 ]; } &&
		echo "ok   $name" || { echo "FAIL $name"; fails=$((fails + 1)); }
}
t "an ARC-S card, nothing mounted: accepted" pass X=
t "another boot partition UUID: refused" refuse BOOT=00000000-0000-0000-0000-000000000000
t "another label: refused" refuse LABEL=BOOT
t "another root partition UUID: refused" refuse ROOT=11111111-0000-0000-0000-000000000000
t "something mounted: refused" refuse MOUNTED=/run/media/x/ARCSBOOT
t "lsblk can't say what is mounted: refused" refuse LSBLK_FAILS=1
(die() { exit 1; }; arcs_card_check /dev/null-not-there) > /dev/null 2>&1 &&
	{ echo "FAIL not a block device"; fails=$((fails + 1)); } || echo "ok   not a block device: refused"
fi

if [ $fails -ne 0 ]; then echo "$fails card layout check(s) failed"; exit 1; fi
echo "ok: the card writers' layout check"

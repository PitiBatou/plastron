#!/bin/sh
# Checks the ARC-S's datapart (board/arcs/rootfs-overlay/etc/init.d/datapart)
# on the host, with stand-in commands: its fsck helpers pass each check's
# result on (0/1 sound, 4 and up for exFAT, 2 and up for FAT not), and card 2's
# folders bind all or none (card2_bind), and the games partition is named
# only once formatted (create). The functions are taken from the
# script itself, so this tests what ships. No card, no root.
set -u
D=$(dirname "$0")/../buildroot/board/arcs/rootfs-overlay/etc/init.d/datapart
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# fsck helpers, with od, dd and the fsck tools standing in
mkdir -p "$T/bin"
printf '#!/bin/sh\necho "$FLAGS"\n' > "$T/bin/od"
printf '#!/bin/sh\nprintf FAT32\n' > "$T/bin/dd"
printf '#!/bin/sh\nexit $FSCK\n' > "$T/bin/fsck.exfat"
cp "$T/bin/fsck.exfat" "$T/bin/fsck.fat"
chmod +x "$T/bin/"*
sed -n '/^exfat_dirty() {/,/^}/p;/^fat_dirty() {/,/^}/p;/^repair() {/,/^}/p;/^repair_fat() {/,/^}/p' "$D" | sed 's#/dev/kmsg#/dev/null#g' > "$T/repair.sh"
cat > "$T/repair-run.sh" <<'EOF'
. "$1"
t() { FLAGS=$1 FSCK=$2; export FLAGS FSCK; $3 /dev/x; rc=$?; [ "$rc" = "$4" ] && echo "ok   $5" || echo "FAIL $5 (got $rc)"; }
t 0 9 repair 0      "exFAT clean: not checked, sound"
t 2 0 repair 0      "exFAT dirty, nothing found"
t 2 1 repair 1      "exFAT dirty, errors corrected"
t 2 4 repair 4      "exFAT dirty, errors left: 4 passed on"
t 2 8 repair 8      "exFAT dirty, check failed: 8 passed on"
t 0 9 repair_fat 0  "FAT clean"
t 1 1 repair_fat 1  "FAT dirty, repaired"
t 1 2 repair_fat 2  "FAT dirty, not checked: 2 passed on"
EOF
out=$(PATH="$T/bin:$PATH" sh "$T/repair-run.sh" "$T/repair.sh")
echo "$out"
fails=$((fails + $(echo "$out" | grep -c '^FAIL')))

# card2_bind, with mount, umount and the card's folders standing in
sed -n '/^card2_bind() {/,/^}/p' "$D" | sed 's#/dev/kmsg#/dev/null#g' > "$T/bind.sh"
cat > "$T/bind-run.sh" <<'EOF'
. "$1"; L=$2
MOUNT=/c1 MOUNT2=/c2 CARD1_VIEW=/v
CARD2_FOLDERS="Roms Bios Music Audiobooks Books Overlays Saves .userdata/shared"
mount() { [ "$2" = "$FAILSRC" ] && return 1; echo "bind $3" >> "$L"; return 0; }
umount() { echo "umount $1" >> "$L"; }
mkdir() { return 0; }
card2_has() { case " $HAS " in *" $1 "*) return 0;; esac; return 1; }
card2_refuse() { echo "refuse $*" >> "$L"; }
t() { : > "$L"; HAS=$2 FAILSRC=$3; card2_bind; rc=$?; got=$(tr '\n' '|' < "$L")
	[ "$rc|$got" = "$4" ] && echo "ok   $1" || echo "FAIL $1 (got $rc|$got)"; }
ALL="Roms Bios Music Audiobooks Books Overlays Saves .userdata/shared"
t "card 2: all folders bind" "$ALL" "" "0|bind /v|bind /c1/Roms|bind /c1/Bios|bind /c1/Music|bind /c1/Audiobooks|bind /c1/Books|bind /c1/Overlays|bind /c1/Saves|bind /c1/.userdata/shared|"
t "card 2: only the folders it has" "Roms Saves" "" "0|bind /v|bind /c1/Roms|bind /c1/Saves|"
t "card 2: card 1's view fails, refused" "$ALL" "/c1" "1|umount /c2|refuse (card 1's view at /v would not bind)|"
t "card 2: Saves fails, all undone last first" "$ALL" "/c2/Saves" "1|bind /v|bind /c1/Roms|bind /c1/Bios|bind /c1/Music|bind /c1/Audiobooks|bind /c1/Books|bind /c1/Overlays|umount /c1/Overlays|umount /c1/Books|umount /c1/Audiobooks|umount /c1/Music|umount /c1/Bios|umount /c1/Roms|umount /v|umount /c2|refuse (Saves would not bind over card 1's)|"
t "card 2: the first folder fails" "$ALL" "/c2/Roms" "1|bind /v|umount /v|umount /c2|refuse (Roms would not bind over card 1's)|"
EOF
out=$(sh "$T/bind-run.sh" "$T/bind.sh" "$T/bind.log")
echo "$out"
fails=$((fails + $(echo "$out" | grep -c '^FAIL')))

# card2's mounts, with everything around them standing in: a clean games card
# is looked at read-only and made writable where it is; a dirty one is let
# go, checked, and mounted again; a system card is let go and refused
sed -n '/^exfat_dirty() {/,/^}/p;/^fat_dirty() {/,/^}/p;/^repair() {/,/^}/p;/^repair_fat() {/,/^}/p;/^card2() {/,/^}/p' "$D" |
	sed "s#/dev/kmsg#/dev/null#g;s#/sys/class/block#$T/sys2#g;s#/sys/block#$T/sys2#g" > "$T/card2.sh"
cat > "$T/card2-run.sh" <<'EOF'
. "$1"; T=$2; L=$T/card2.log
CARD2=/dev/mmcblk2 MOUNT=/c1 MOUNT2=$T/c2 CARD2_STAMP=$T/stamp
CARD2_SYSTEM_FILES="extlinux Image"
mkdir -p "$T/sys2/mmcblk2p1" "$T/sys2/mmcblk2/queue" "$T/c2"
card2_inserted() { return 0; }
blkid() { echo '/dev/mmcblk2p1: LABEL="GAMES" UUID="1234-5678" TYPE="exfat"'; }
od() { echo "$FLAGS"; }
mount() { echo "mount $*" | sed "s#$T##g" >> "$L"; }
umount() { echo "umount $*" | sed "s#$T##g" >> "$L"; }
fsck.exfat() { echo fsck >> "$L"; return $FSCK; }
card2_bind() { echo bind >> "$L"; }
card2_warn() { :; }
card2_refuse() { echo "refuse $*" >> "$L"; }
t() { : > "$L"; rm -f "$T/c2/Image"; FLAGS=$2 FSCK=$3; [ -n "$4" ] && : > "$T/c2/$4"; card2; wait
	got=$(tr '\n' '|' < "$L")
	[ "$got" = "$5" ] && echo "ok   $1" || echo "FAIL $1 (got $got)"; }
t "card 2 clean: looked at read-only, then writable where it is" 0 0 "" \
	"mount -t exfat -o ro,noatime /dev/mmcblk2p1 /c2|mount -o remount,rw,noatime /c2|bind|"
t "card 2 dirty: let go, checked, mounted again" 2 1 "" \
	"mount -t exfat -o ro,noatime /dev/mmcblk2p1 /c2|umount /c2|fsck|mount -t exfat -o noatime /dev/mmcblk2p1 /c2|bind|"
t "card 2 dirty with errors left: refused, not mounted" 2 4 "" \
	"mount -t exfat -o ro,noatime /dev/mmcblk2p1 /c2|umount /c2|fsck|refuse failed its filesystem check (fsck status 4)|"
t "card 2 with a kernel on it: let go and refused" 0 0 Image \
	"mount -t exfat -o ro,noatime /dev/mmcblk2p1 /c2|umount /c2|refuse looks like a system card (its GAMES partition has Image)|"
EOF
out=$(sh "$T/card2-run.sh" "$T/card2.sh" "$T" 2> "$T/card2.err")
echo "$out"
[ -n "$out" ] || { cat "$T/card2.err"; bad "card2 didn't run"; }
fails=$((fails + $(echo "$out" | grep -c '^FAIL')))

# create, on a card image with sfdisk itself: the games partition is tortos-new
# until mkfs.exfat has ended and tortos after; a first boot cut at mkfs is
# finished by the next, and nothing named tortos is formatted. partx and
# mkfs.exfat stand in, and /sys is made from the image's table
if command -v sfdisk > /dev/null; then
sed -n '/^to_log() {/,/^}/p;/^part() {/,/^}/p;/^create() {/,/^}/p' "$D" |
	sed "s#/dev/kmsg#/dev/null#g;s#/sys/class/block#$T/sys#g" > "$T/create.sh"
cat > "$T/create-run.sh" <<'EOF'
. "$1"; T=$2
CARD=$T/mmcblk1 DATA_LABEL=TORTOS
# The table as the kernel would show it
sys() {
	rm -rf "$T/sys"; mkdir -p "$T/sys"
	sfdisk -d "$CARD" | sed -n 's/^.*mmcblk1p\([0-9]*\) : start= *\([0-9]*\), size= *\([0-9]*\),.*name="\([^"]*\)".*/\1 \2 \3 \4/p' |
	while read -r n start size name; do
		d=$T/sys/mmcblk1p$n; mkdir -p "$d"
		echo "$n" > "$d/partition"; echo "$start" > "$d/start"; echo "$size" > "$d/size"
		echo "PARTNAME=$name" > "$d/uevent"
	done
}
partx() { sys; }
mkfs.exfat() { for a; do dev=$a; done; echo "$dev" >> "$T/mkfs.log"; [ -z "$MKFS_FAIL" ]; }
names() { sfdisk -d "$CARD" | sed -n 's/.*name="\([^"]*\)".*/\1/p' | tr '\n' ' '; }
t() { [ "$2" = "$3" ] && echo "ok   $1" || echo "FAIL $1 (got $2)"; }
card() {
	rm -f "$CARD"; truncate -s 64M "$CARD"
	printf 'label: gpt\nstart=2048, size=2048, name=boot\nsize=2048, name=rootfs\nsize=2048, name=plastron-state\n' |
		sfdisk --quiet "$CARD"
	sys; : > "$T/mkfs.log"
}
card
MKFS_FAIL=1; create; rc=$?
t "first boot cut at mkfs: the partition stays tortos-new" "$rc $(names)" "1 boot rootfs plastron-state tortos-new "
sys; : > "$T/mkfs.log"
MKFS_FAIL=; create; rc=$?
t "the next boot formats that partition and names it tortos" "$rc $(names)$(cat "$T/mkfs.log")" "0 boot rootfs plastron-state tortos /dev/mmcblk1p4"
t "it starts after the state partition, 4 MiB aligned" "$(cat "$T/sys/mmcblk1p4/start")" 8192
card
create; rc=$?
t "a whole first boot: one partition added, formatted, named tortos" "$rc $(names)$(cat "$T/mkfs.log")" "0 boot rootfs plastron-state tortos $T/mmcblk1p4"
EOF
out=$(sh "$T/create-run.sh" "$T/create.sh" "$T" 2> "$T/create.err")
echo "$out"
[ -n "$out" ] || { cat "$T/create.err"; bad "create didn't run"; }
fails=$((fails + $(echo "$out" | grep -c '^FAIL')))
else echo "skip create: no sfdisk here"; fi

# One card 2 layout: datapart and card2-migrate both read /etc/arcs-card2.conf,
# which names all four, and neither names a folder list of its own
O=$(dirname "$0")/../buildroot/board/arcs/rootfs-overlay
M=$O/usr/sbin/card2-migrate
if (set -u; . "$O/etc/arcs-card2.conf"; [ -n "$MOUNT$MOUNT2$CARD1_VIEW" ] &&
	[ "$(echo $CARD2_FOLDERS | wc -w)" -eq 8 ]) &&
	grep -q '^\. /etc/arcs-card2.conf$' "$D" && grep -q 'arcs-card2.conf}"$' "$M" &&
	! grep -qE '^(CARD2_FOLDERS|FOLDERS)="' "$D" "$M"; then
	echo "ok   card 2's layout: one file, read by datapart and card2-migrate"
else
	echo "FAIL card 2's layout isn't one file read by both"; fails=$((fails + 1))
fi

sh -n "$D" || { bad "datapart's syntax"; }
if [ $fails -ne 0 ]; then echo "$fails datapart check(s) failed"; exit 1; fi
echo "ok: datapart's fsck results, card 2's binds and the games partition's making"

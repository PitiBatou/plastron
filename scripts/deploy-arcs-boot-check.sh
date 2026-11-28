#!/bin/sh
# Checks scripts/deploy-arcs-boot.sh and its device half, arcs-boot-swap.sh,
# on the host: a folder stands in for the boot partition, and stand-ins for
# ssh (run here), mount, umount, df and sync. A failure is made at every
# step (each SSH call, each rename), and afterwards the live Image.lz4 and DTB
# must be the old ones, whole, with no .new left; or, when it succeeded,
# the new ones live and the old as .prev. No device, no root.
set -u
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
DTB=rk3566-anbernic-rg-arc-s.dtb
REALMV=$(command -v mv)
# No cache to drop here
DROP=/dev/null
export DROP
fails=0

mkdir -p "$T/bin" "$T/out"
# ssh HOST CMD: CMD run here; the Nth call fails when SSH_FAIL=N
cat > "$T/bin/ssh" <<EOF
#!/bin/sh
n=\$((\$(cat "$T/ssh.n" 2> /dev/null || echo 0) + 1)); echo \$n > "$T/ssh.n"
[ "\$n" = "\${SSH_FAIL:-0}" ] && exit 255
shift
exec sh -c "\$*"
EOF
# mv: the Nth call fails when MV_FAIL=N
cat > "$T/bin/mv" <<EOF
#!/bin/sh
n=\$((\$(cat "$T/mv.n" 2> /dev/null || echo 0) + 1)); echo \$n > "$T/mv.n"
[ "\$n" = "\${MV_FAIL:-0}" ] && exit 1
exec $REALMV "\$@"
EOF
printf '#!/bin/sh\nexit 0\n' > "$T/bin/mount"
cp "$T/bin/mount" "$T/bin/umount"
cp "$T/bin/mount" "$T/bin/sync"
cat > "$T/bin/df" <<'EOF'
#!/bin/sh
echo "Filesystem 1K-blocks Used Available"
echo "x 65390 0 ${DF_FREE:-28704}"
EOF
chmod +x "$T/bin/"*
head -c 300000 /dev/urandom > "$T/out/Image.lz4"
head -c 6000 /dev/urandom > "$T/out/$DTB"

# A boot partition with the old files, and whether it ends as it should
boot() {
	rm -rf "$T/boot" "$T/ssh.n" "$T/mv.n"
	mkdir -p "$T/boot/device_trees"
	printf old-image > "$T/boot/Image.lz4"
	printf old-prev > "$T/boot/Image.lz4.prev"
	printf old-dtb > "$T/boot/device_trees/$DTB"
	echo "/dev/mmcblk1p1 $T/boot vfat rw 0 0" > "$T/mounts"
}
untouched() {
	[ "$(cat "$T/boot/Image.lz4")" = old-image ] &&
		[ "$(cat "$T/boot/device_trees/$DTB")" = old-dtb ] &&
		[ ! -e "$T/boot/Image.lz4.new" ] && [ ! -e "$T/boot/device_trees/$DTB.new" ]
}
live_kept() {
	[ "$(cat "$T/boot/Image.lz4")" = old-image ] && [ "$(cat "$T/boot/device_trees/$DTB")" = old-dtb ]
}
deployed() {
	cmp -s "$T/boot/Image.lz4" "$T/out/Image.lz4" && cmp -s "$T/boot/device_trees/$DTB" "$T/out/$DTB" &&
		[ "$(cat "$T/boot/Image.lz4.prev")" = old-image ] &&
		[ "$(cat "$T/boot/device_trees/$DTB.prev")" = old-dtb ] &&
		[ ! -e "$T/boot/Image.lz4.new" ] && [ ! -e "$T/boot/device_trees/$DTB.new" ]
}
deploy() {
	PATH="$T/bin:$PATH" MOUNTS="$T/mounts" ARCS_HOST=test ARCS_BOOT_MNT="$T/boot" \
		ARCS_BOOT_SWAP="$T/swap.sh" ARCS_BOOT_OUT="$T/out" \
		sh scripts/deploy-arcs-boot.sh > "$T/log" 2>&1
}
t() {
	name=$1 want=$2
	shift 2
	boot
	(export "$@"; deploy)
	rc=$?
	if [ "$want" = deployed ]; then
		[ $rc -eq 0 ] && deployed && { echo "ok   $name"; return; }
	elif [ "$want" = live_kept ]; then
		[ $rc -ne 0 ] && live_kept && { echo "ok   $name"; return; }
	else
		[ $rc -ne 0 ] && untouched && { echo "ok   $name"; return; }
	fi
	echo "FAIL $name (exit $rc)"; sed 's/^/     /' "$T/log"
	fails=$((fails + 1))
}

t "deployed: new live, old as .prev" deployed X=
t "no SSH at all" untouched SSH_FAIL=1
t "prepare unreachable" untouched SSH_FAIL=2
t "Image.lz4 cut off in transfer" untouched SSH_FAIL=3
t "the DTB cut off in transfer" untouched SSH_FAIL=4
# Commit never reached the device: the live files kept, the .new ones left
# (not removed blindly: a commit that did start may be running)
t "commit unreachable: live kept" live_kept SSH_FAIL=5
for m in 1 2 3 4; do
	t "rename $m of 4 fails: undone" untouched MV_FAIL=$m
done

# A partition without its DTB is refused before anything is written
boot
rm "$T/boot/device_trees/$DTB"
PATH="$T/bin:$PATH" MOUNTS="$T/mounts" sh scripts/arcs-boot-swap.sh prepare "$T/boot" /dev/mmcblk1p1 $DTB 400 2> /dev/null
if [ $? -ne 0 ] && [ "$(cat "$T/boot/Image.lz4")" = old-image ] && [ -e "$T/boot/Image.lz4.prev" ]; then
	echo "ok   no DTB on the partition: refused, nothing removed"
else echo "FAIL no DTB on the partition"; fails=$((fails + 1)); fi

# Another partition at the mount point is refused
boot
echo "/dev/mmcblk1p4 $T/boot vfat rw 0 0" > "$T/mounts"
if ! PATH="$T/bin:$PATH" MOUNTS="$T/mounts" sh scripts/arcs-boot-swap.sh prepare "$T/boot" /dev/mmcblk1p1 $DTB 400 2> /dev/null; then
	echo "ok   another partition at the mount point: refused"
else echo "FAIL another partition at the mount point"; fails=$((fails + 1)); fi

# Short of room: the .prev files go, nothing live
boot
PATH="$T/bin:$PATH" MOUNTS="$T/mounts" DF_FREE=100 sh scripts/arcs-boot-swap.sh prepare "$T/boot" /dev/mmcblk1p1 $DTB 400 2> /dev/null
if [ $? -ne 0 ] && [ ! -e "$T/boot/Image.lz4.prev" ] && [ "$(cat "$T/boot/Image.lz4")" = old-image ]; then
	echo "ok   no room even without the .prev files: refused, live files kept"
else echo "FAIL short of room"; fails=$((fails + 1)); fi

# A .new whose checksum is wrong is never renamed in
boot
printf bad > "$T/boot/Image.lz4.new"
cp "$T/out/$DTB" "$T/boot/device_trees/$DTB.new"
PATH="$T/bin:$PATH" MOUNTS="$T/mounts" sh scripts/arcs-boot-swap.sh commit "$T/boot" $DTB \
	"$(sha256sum < "$T/out/Image.lz4" | cut -d' ' -f1)" "$(sha256sum < "$T/out/$DTB" | cut -d' ' -f1)" 2> /dev/null
if [ $? -ne 0 ] && untouched; then
	echo "ok   a damaged Image.lz4.new: not renamed in, removed"
else echo "FAIL a damaged Image.lz4.new"; fails=$((fails + 1)); fi

# A rename fails once the connection has gone (stderr a pipe with no reader):
# still undone
boot; rm -f "$T/mv.n"
cp "$T/out/Image.lz4" "$T/boot/Image.lz4.new"
cp "$T/out/$DTB" "$T/boot/device_trees/$DTB.new"
(PATH="$T/bin:$PATH" MOUNTS="$T/mounts" MV_FAIL=2 sh scripts/arcs-boot-swap.sh commit "$T/boot" $DTB \
	"$(sha256sum < "$T/out/Image.lz4" | cut -d' ' -f1)" "$(sha256sum < "$T/out/$DTB" | cut -d' ' -f1)" 2>&1;
	echo $? > "$T/rc") | true
n=0; until [ -s "$T/rc" ] || [ $n -ge 50 ]; do sleep 0.1; n=$((n + 1)); done
if [ "$(cat "$T/rc" 2> /dev/null)" = 1 ] && untouched; then
	echo "ok   a rename fails with the connection gone: undone"
else echo "FAIL a rename fails with the connection gone (exit $(cat "$T/rc" 2> /dev/null))"; fails=$((fails + 1)); fi

sh -n scripts/deploy-arcs-boot.sh && sh -n scripts/arcs-boot-swap.sh || { echo "FAIL syntax"; fails=$((fails + 1)); }
if [ $fails -ne 0 ]; then echo "$fails deploy-arcs-boot check(s) failed"; exit 1; fi
echo "ok: deploy-arcs-boot leaves the live kernel whole on every failure"

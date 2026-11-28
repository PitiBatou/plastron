# The RG ARC-S card's identity, for the PC-side scripts that write one in a
# reader (update-arcs-card.sh, write-arcs-bootloader.sh): sourced after they
# define die. The partition UUIDs and the boot partition's label are those
# fixed in board/arcs/genimage.cfg; scripts/arcs-card-layout-check.sh
# compares them (make check-arcs).
ARCS_BOOT_UUID=3d4531bb-dc78-4f7a-a996-10bb7da5608b
ARCS_ROOT_UUID=ba3dd5af-74fe-4dce-9aff-471a5312e2ea
ARCS_BOOT_LABEL=ARCSBOOT

# $1, a card's device (/dev/sdX): its first two partitions into P1 and P2,
# and die unless it is an ARC-S card with nothing on it mounted. Every
# ARC-S card has these UUIDs: a spare can't be told from the main card here
arcs_card_check() {
	[ -b "$1" ] || die "$1 is not a block device"
	case $1 in
	*[0-9]) P1=${1}p1 P2=${1}p2 ;;	# /dev/mmcblk0, /dev/nvme0n1
	*) P1=${1}1 P2=${1}2 ;;		# /dev/sdg
	esac
	[ "$(lsblk -dno PARTUUID "$P1" 2>/dev/null)" = $ARCS_BOOT_UUID ] ||
		die "$P1 isn't an ARC-S boot partition (partition UUID)"
	[ "$(lsblk -dno LABEL "$P1" 2>/dev/null)" = $ARCS_BOOT_LABEL ] ||
		die "$P1 isn't labelled $ARCS_BOOT_LABEL"
	[ "$(lsblk -dno PARTUUID "$P2" 2>/dev/null)" = $ARCS_ROOT_UUID ] ||
		die "$P2 isn't an ARC-S root partition (partition UUID)"
	# An lsblk that fails is no answer, not "nothing mounted"
	mounted=$(lsblk -no MOUNTPOINTS "$1") || die "lsblk couldn't list $1's mount points"
	if echo "$mounted" | grep -q .; then
		die "something on $1 is mounted (unmount it first: udisksctl unmount -b $P1)"
	fi
}

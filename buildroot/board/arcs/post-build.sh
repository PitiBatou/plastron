#!/bin/sh
# Install the developer's SSH public key, if local/authorized_keys exists.
# local/ is gitignored, so the key never lands in the repository. As on the
# Pixel 2 (board/px2/post-build.sh), without the TortOS parts, which come in
# phase 2.
set -eu
KEYS=$BR2_EXTERNAL_PX2_PATH/../local/authorized_keys

if [ -f "$KEYS" ]; then
	install -d -m 700 "$TARGET_DIR/root/.ssh"
	install -m 600 "$KEYS" "$TARGET_DIR/root/.ssh/authorized_keys"
fi

# Finder leaves .DS_Store files in the overlay folders on a Mac
find "$TARGET_DIR" -name .DS_Store -delete

# The data partition's mount point, made here as on the Pixel 2: nothing can
# be made on the read-only root at boot, and datapart's mkdir would fail,
# leaving the partition unmounted
mkdir -p "$TARGET_DIR/mnt/SDCARD"

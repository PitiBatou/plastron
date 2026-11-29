# RikuGame: plastron on the Anbernic RG ARC-S

This is the `arc-s` branch of plastron. It is part of RikuGame
("ree-koo-gah-meh", リクガメ, Japanese for "tortoise"), a port of TortOS, diatom
and plastron to the Anbernic RG ARC-S (Rockchip RK3566). The branch adds a
third device beside the GKD Pixel 2 and the TrimUI Brick. It is based on
upstream's `main` at b897f7c.

This file is a map for merging: it shows where the branch differs from
upstream. [DECISIONS.md](DECISIONS.md) gives the reason and the measurements
behind each choice.

## How the branch is laid out

- **The device:**
  - `buildroot/configs/arcs_defconfig`.
  - `buildroot/board/arcs/tortos.config`, merged into it for TortOS.
  - `buildroot/board/arcs/`, wholly ours.
- **Its packages:** `buildroot/package/batleds` and
  `buildroot/package/card2-libmerge`.
- **Its scripts:**
  - the `scripts/arcs-*`, `scripts/*-arcs-*` and `scripts/card2-*` files,
  - `scripts/alsa-conf-check.c`,
  - the checks that `make check-arcs-scripts` runs.
- **Upstream's files:** every change carries a `RikuGame` marker. The last
  table lists these files.

Each feature below says what it does, then lists its files:

- **Ours:** files that are wholly ours.
- **Hooks:** the places where upstream's files are touched.
- **Checks:** what tests it.

## Building

| Target | What it makes |
|---|---|
| `make arcs` | the card image, `out/arcs-sdcard.img` |
| `make check-arcs` | every check of what an ARC-S card carries |
| `make check-arcs-scripts` | plastron's own part of `check-arcs` |
| `make arcs-bootloader` | the bootloader region, built from source |
| `make arcs-bootloader-diag` | the same with extra bootstage marks, for timing. It is never shipped. |
| `make release-arcs` | `RikuGame-v<version>-arcs.img.xz`, `-sources.tar`, `SHA256SUMS` and `BUILDINFO` |
| `make third-party-arcs` | the package list. It is on the card as `Licenses/plastron-packages.md`. |

`make check-arcs` runs three things, in this order:

1. TortOS's `make check`, in its checkout (`TORTOS_SRC`).
2. diatom's `make check-all`, in its checkout (`DIATOM_SRC`).
3. `check-arcs-scripts`.

It passes before any card leaves the bench. `make arcs` doesn't run it,
because `make arcs` builds in Docker.

- **Ours:** `buildroot/configs/arcs_defconfig`,
  `buildroot/board/arcs/tortos.config`.
- **Hooks:**
  - `Makefile`: the targets above.
  - `scripts/build.sh`: `FLAVOR=arcs` and its `tortos.config`. Buildroot's
    tarball is checked by SHA-256.
  - `buildroot/Config.in` and `buildroot/external.mk`: the two packages.
- **Checks:** `make check-arcs`.

## Kernel

The kernel is kernel.org 7.3.5. It carries ROCKNIX's RK3566 patches,
ROCKNIX's joypad driver (`3-rocknix-joypad.patch`) and two patches of ours:

- `4-arcs-joypad-declare-mode.patch`: the joypad declares `BTN_MODE`.
  adc-keys forwards the MODE key to the joypad, and without the declaration
  the key is dropped.
- `5-arcs-thermal-staged-cooling.patch`: it adds trips at 80 and 85 C to the
  ARC-S board file. Each trip from 70 C up gets its own range of CPU
  frequencies. The CPU then slows in steps before the SoC's 95 C reset. The
  GPU keeps the base tree's cooling.

`scripts/kernel-config.sh` makes `linux.config` from ROCKNIX's config and our
delta. The Wi-Fi and Bluetooth firmware and the regulatory database are built
into the kernel. The boot partition carries the kernel LZ4-compressed, as
`Image.lz4`.

- **Ours:** `buildroot/board/arcs/patches/linux`, `linux.config.rocknix`,
  `linux-arcs.config`, `linux.config`, `post-image.sh` (`Image.lz4`).
- **Hooks:**
  - `scripts/kernel-config.sh`: it takes any board by name.
  - `buildroot/external.mk`: `CONFIG_EXTRA_FIRMWARE_DIR`, for the ARC-S's
    kernel config only.
- **Checks:** none.

## Bootloader

The bootloader is U-Boot v2026.01. It is built from source, the way ROCKNIX
20260901 builds it for the RK3566. It carries ROCKNIX's patches and the
Brick's LZ4 decoder patch (`0010-lz4-decoder-at-speed`).

Rockchip's BL31 and DDR init are prebuilt blobs. They come from rkbin at a
pinned commit and are checked by SHA-256.

The built region is committed, and every image carries that copy.

`arcs-boottime` is built beside the bootloader. Run on the device, it prints
the seconds from power-on to the kernel's start.

- **Ours:**
  - `scripts/build-arcs-bootloader.sh`.
  - `buildroot/board/arcs/u-boot/`.
  - `buildroot/board/arcs/bootloader/`: the region, `SHA256SUMS` and
    `region.sha256`.
  - `scripts/arcs-boottime.c`.
- **Hooks:**
  - `Makefile`: `arcs-bootloader` and `arcs-bootloader-diag`.
  - `scripts/release.sh`: the bootloader's sources go in the release tar.
- **Checks:** `post-image.sh` checks the committed files against
  `SHA256SUMS`. It checks the assembled region against `region.sha256`.

## Card layout

The card's partitions:

- Boot.
- A squashfs root.
- A state partition. It holds Bluetooth bonds and headset volumes, as on the
  Brick.
- The `TORTOS` exFAT data partition. It is made at first boot.

The root's partition UUID is fixed, because `extlinux.conf` mounts the root
by that UUID. `scripts/arcs-card-layout.sh` gives the layout to the update
and deploy scripts.

- **Ours:** `buildroot/board/arcs/genimage.cfg`, `extlinux.conf`,
  `post-image.sh`, `rootfs-overlay/etc/init.d/datapart`,
  `scripts/arcs-card-layout.sh`.
- **Hooks:** none.
- **Checks:** `scripts/arcs-card-layout-check.sh`,
  `scripts/datapart-check.sh`.

## The system's scripts

These are in `buildroot/board/arcs/rootfs-overlay`:

| Script | What it does |
|---|---|
| `S01governor` | Sets performance until the splash ends, then ondemand, as on the Brick and the Pixel 2. |
| `S40usbgadget` | USB networking over the DC port (CDC NCM), as on the Pixel 2. |
| `S45sound` | Sets the speaker to a sane volume at boot. |
| `S50batlog`, `batlog` | The battery logger. It runs only while `batlog/batlog.on` is on the boot partition. |
| `S99bootdone` | Records when init finished. |
| `bluetooth` | Bluetooth through the kernel's H5 bind and rfkill. It rebinds a chip left bound with no `hci0`. |
| `wpa_supplicant` | Wi-Fi on and off, as on the Brick. |
| `datapart` | The data partition and card 2 (below). It keeps RCU grace periods expedited after boot, as on the Brick. |
| `adckeys-hold` | Holds adc-keys open, so the MODE key reaches the joypad. |
| `default.script.d/ntp` | One NTP sync on each Wi-Fi lease. The time is written to the hardware clock. |

- **Ours:** `buildroot/board/arcs/rootfs-overlay`, `post-build.sh`.
- **Hooks:** none.
- **Checks:**
  - `scripts/bluetooth-check.sh`: the daemons' PID files.
  - `scripts/datapart-check.sh`.

## Battery lights

`batleds` drives the battery light:

- amber while charging,
- flashing red when the battery is low,
- green otherwise.

`inittab` keeps it running while the system is up.

- **Ours:** `buildroot/package/batleds`, `rootfs-overlay/etc/inittab`,
  `tortos-overlay/etc/inittab`.
- **Hooks:** `buildroot/Config.in`, `buildroot/external.mk`.
- **Checks:** none.

## Sound

HDMI is card 0, so `asound.conf` names the RK817. A USB DAC is card 2. It is
mixed behind a software volume, as on the Pixel 2.

The speaker's amplifier hangs off the headphone outputs. `jackswitch`
therefore switches the speaker on and off, not the outputs' mux.

- **Ours:** `rootfs-overlay/etc/asound.conf`, `S45sound`,
  `scripts/alsa-conf-check.c`.
- **Hooks:**
  - `buildroot/package/jackswitch`: the speaker switch.
  - `docker/Dockerfile`: `libasound2-dev`, for the check.
- **Checks:** `post-build.sh` builds `alsa-conf-check.c`. The build fails
  when alsa-lib can't parse the configuration, or when a named PCM is
  missing.

## TortOS, diatom and the picture

TortOS and diatom are built for the `arcs` device. TortOS's device file is
`src/device/arcs.c`, and diatom's port is `port/arcs.c`. They are built with
the Pixel 2's libraries, Mesa's Panfrost for the Mali-G52, and SDL2_ttf for
diatom's performance overlay.

TortOS's About shows its commit. The ARC-S carries no updater, because no
release feed carries its images. It gets `btplayer`, as the Brick does.

- **Ours:** none.
- **Hooks:**
  - `package/tortos`: `BR2_PACKAGE_TORTOS_DEVICE`, the commit, no updater,
    `btplayer` and `dbus`.
  - `package/diatom`: the port by name, and `sdl2_ttf`.
  - `package/mesa3d-px2`: built for the ARC-S too.
- **Checks:** none.

## Boot splash

The splash is TortOS's boot animation. It is turned for the ARC-S's portrait
panel, and it is also drawn on HDMI.

- **Ours:** `buildroot/package/splash/frames-arcs.bin`.
- **Hooks:**
  - `scripts/make-splash-frames.py`: `--arcs`.
  - `package/splash`: `splash.mk` and `src/splash.c`.
- **Checks:** none.

## TortOS updates within a version

plastron's `/etc/init.d/tortos` is shared with the Pixel 2 and the Brick. It
copies the image's TortOS onto the card only when the card has none, or has
an older version.

On the ARC-S, a rebuilt TortOS or diatom with the same version reaches the
card too:

1. `post-build.sh` hashes the image's `TortOS/` folder into `TortOS/BUILD`.
2. `tortos-stamp` runs just before the shared script. When the versions
   match and the stamps don't, it removes the card's `launch.sh`.
3. The shared script then copies TortOS, as it does onto a card with none.

Only TortOS's own files are copied.

The card needs room for the rebuilt copy. The room needed is `SIZE_KB`, less
what the card's copy takes, plus 8 MB. `SIZE_KB` is the payload's size in
32 KB clusters, and `post-build.sh` sets it. When the card lacks that room,
it keeps its TortOS, and the kernel log says why.

- **Ours:** `post-build.sh`, `tortos-overlay/etc/init.d/tortos-stamp`.
- **Hooks:** none.
- **Checks:** none.

## The second SD card

The second slot is optional. Without a card 2, nothing changes.

A games card in it at boot is mounted at `/mnt/SDCARD2`. The card is exFAT
or FAT32, with one partition. `/etc/arcs-card2.conf` names the folders that
card 2 can provide:

- `Roms`
- `Bios`
- `Music`
- `Audiobooks`
- `Overlays`
- `Saves`
- `.userdata/shared`

Each of these folders that card 2 has is bind-mounted over the system card's
folder. TortOS and diatom therefore see the same paths. `.userdata/arcs`
holds this device's settings, and it stays on the system card.

- Card 2 is never formatted. It gets the same dirty-flag repair as the system
  card: `fsck.exfat`, or `fsck.fat` for FAT32. Nothing else is written.
- A system card in slot 2 is refused, before any repair or read-write mount.
  Any of these marks one:
  - a plastron card,
  - more than one partition,
  - a boot partition's label,
  - a boot partition's files.

  The reason goes to the kernel log and to
  `.userdata/arcs/logs/card2.log`.
- The binds go on all or none. On a failure, the binds already made are
  undone, last first.
- Saves and states written to the system card while card 2 was out are
  reported in the same two logs. A background scan finds them, off the
  boot's path.
- At shutdown the binds come off first, then card 2, then the system card.

Moving data is deliberate. `card2-migrate` copies folders from the system
card to card 2:

- It is a dry run unless given `--copy`.
- It never overwrites unless given `--newer`. Card 2's older copy is then
  moved aside first.

TortOS's `library.db` is SQLite in WAL mode, so it is never copied as files.
`card2-libmerge` merges it row by row:

- Play sessions are added.
- Favourites and achievements are unioned.
- Settings keep card 2's.

Before the merge, it saves both databases whole to
`.userdata/arcs/library-merge-*`.

- **Ours:** `rootfs-overlay/etc/init.d/datapart`,
  `rootfs-overlay/etc/arcs-card2.conf`, `rootfs-overlay/usr/sbin/card2-migrate`,
  `buildroot/package/card2-libmerge`.
- **Hooks:** `buildroot/Config.in`, `buildroot/external.mk`.
- **Checks:**
  - `scripts/datapart-check.sh`.
  - `scripts/card2-migrate-check.sh`.
  - `scripts/card2-libmerge-check.sh`, which runs on
    `scripts/fixtures/tortos-library-schema.sql`.

## Cards and boot files on a running device

| Script | What it does |
|---|---|
| `scripts/update-arcs-card.sh` | Updates a card in the PC from a finished build. It keeps the card's data partition. It reads everything back past the page cache. `--verify` compares a card again and writes nothing. |
| `scripts/deploy-arcs-boot.sh` | Puts a new kernel and boot files on the device over SSH. `arcs-boot-swap.sh` undoes it on failure. |
| `scripts/deploy-arcs-bootloader.sh` | Writes a bootloader region over SSH. The old region is saved on card 1. `arcs-bootloader-write.sh` runs on the device. |
| `scripts/write-arcs-bootloader.sh` | Writes a bootloader region to a card in the PC. |

- **Ours:** the scripts above, `scripts/arcs-card-layout.sh`.
- **Hooks:** none.
- **Checks:** `scripts/deploy-arcs-boot-check.sh`,
  `scripts/arcs-bootloader-write-check.sh`,
  `scripts/arcs-card-layout-check.sh`,
  `scripts/update-arcs-card-check.sh`.

## Looks and overlays

These go on the card with TortOS:

- The shipped Looks: `Sharp`, `Scanlines`, `LCD Grid` and `Modern`.
- The overlays for the panel and for HDMI (`overlays/HDMI`). They go on the
  card as its `Overlays` folder.

A card's `.userdata/arcs/looks` takes other Looks, for trying. Those are in
no repository or image.

- **Ours:** `buildroot/board/arcs/looks`, `buildroot/board/arcs/overlays`,
  `post-build.sh`.
- **Hooks:** none.
- **Checks:** none.

## Release builds

`make release-arcs` writes to `out/release-arcs`:

- `RikuGame-v<version>-arcs.img.xz`.
- Its sources tar, with our bootloader's sources in it.
- `SHA256SUMS`.
- `BUILDINFO`: the three trees' commits and the cores' SHA-256s.

It builds only from clean trees at `arc-s`. `RELEASE_ANY=1` lifts that for a
trial.

A release image leaves out:

- The bring-up tools: evtest, kmscube, aplay and speaker-test.
  `board/arcs/release.config` drops them.
- The SSH key, dropbear's start and the battery logger. `post-build.sh` drops
  them when `PLASTRON_RELEASE` is set.

The USB gadget stays, for Down To The Wire.

Every image carries these in the card's `Licenses`: the package list, and
plastron's, diatom's, TortOS's and Realtek's notices.

- **Ours:**
  - `buildroot/board/arcs/release.config`.
  - `buildroot/board/arcs/third-party-packages.md`.
  - `post-build.sh`.
  - `scripts/release-arcs-trees.sh`: the trees' check and `BUILDINFO`.
- **Hooks:**
  - `Makefile`: `release-arcs` and `third-party-arcs`.
  - `scripts/release.sh`: the `arcs` device, the RikuGame name and the
    bootloader's sources.
  - `scripts/build.sh`: a release's `release.config`.
  - `scripts/third-party.py`: the device's name. TortOS, diatom and plastron
    are listed from RikuGame's forks, on `arc-s`.
- **Checks:**
  - `scripts/release.sh`, as for upstream's devices. It refuses a release
    whose package list differs from `third-party-packages.md`. It also
    refuses one whose image has `/root/.ssh` or dropbear's start script.
  - `scripts/release-arcs-trees-check.sh`.

## Markers

Every change to one of upstream's files carries a `RikuGame` marker. The
marker takes one of three forms:

- a `RikuGame:` comment over a block,
- a trailing `RikuGame` on a changed line,
- a marker line just above lines that can't carry a comment.

Files wholly ours carry none.

- **Ours:** `scripts/rikugame-marks.py`.
- **Hooks:** none.
- **Checks:** `make check-arcs-scripts` runs it against the merge base with
  `origin/main`.

## Changes to upstream's files

| File | Feature |
|---|---|
| `Makefile` | Building, Bootloader, Release builds |
| `scripts/build.sh` | Building, Release builds |
| `scripts/release.sh` | Bootloader, Release builds |
| `scripts/kernel-config.sh` | Kernel |
| `scripts/third-party.py` | Release builds |
| `scripts/make-splash-frames.py`, `package/splash` | Boot splash |
| `package/tortos`, `package/diatom`, `package/mesa3d-px2` | TortOS, diatom and the picture |
| `package/jackswitch`, `docker/Dockerfile` | Sound |
| `Config.in`, `external.mk` | Building, Kernel, Battery lights, The second SD card |
| `README.md` | Credits (the note at its top), Plans and known issues (the section at its end) |
| `THIRD-PARTY.md` | Credits |

## About this project

RikuGame was built with AI assistance throughout: the code, kernel and build
changes were written by AI coding agents (Anthropic's Claude Opus and Claude
Fable, via Claude Code), working under my direction. I chose the approach, made the design
decisions, and tested every change on real hardware, but I did not write the
code by hand, and it has not been reviewed line by line by an experienced
developer.

RikuGame is an unofficial personal port. It is not affiliated with or
endorsed by Eric Reinsmidt (TortOS, diatom, plastron), the ROCKNIX team, or
Anbernic. Please don't report RikuGame problems to them; their projects
aren't responsible for changes made here.

## Credits

plastron is Eric Reinsmidt's (https://github.com/ericreinsmidt/plastron).

The ARC-S's kernel config, patches and bootloader come from ROCKNIX and its
contributors, and from JELOS before them. Each patch keeps its author's
headers.

The "Anbernic RG ARC-S" section of `THIRD-PARTY.md` has the licenses and
sources. TortOS's `CREDITS.md` names every patch author and upstream project.

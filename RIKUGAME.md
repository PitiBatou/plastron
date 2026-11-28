# RikuGame: plastron on the Anbernic RG ARC-S

This is the `arc-s` branch of plastron, part of RikuGame (陸亀, "tortoise"), a
port of TortOS, diatom and plastron to the Anbernic RG ARC-S (Rockchip
RK3566). It adds a third device beside the GKD Pixel 2 and the TrimUI Brick.
It is based on upstream's `main` at b897f7c.

This file maps where the branch differs from upstream, for merging.
[DECISIONS.md](DECISIONS.md) holds the reasons and measurements behind each
choice.

## How the branch is laid out

- **The device:** `buildroot/configs/arcs_defconfig`, with
  `buildroot/board/arcs/tortos.config` merged in for TortOS, and
  `buildroot/board/arcs/`, wholly ours.
- **Its packages:** `buildroot/package/batleds` and
  `buildroot/package/card2-libmerge`.
- **Its scripts:** the `scripts/arcs-*`, `scripts/*-arcs-*` and
  `scripts/card2-*` files, `scripts/alsa-conf-check.c`, and the checks
  `make check-arcs-scripts` runs.
- **Upstream's files:** every change carries a `RikuGame` marker; the last
  table lists them.

Each feature below says what it does, then its files: **Ours** (wholly ours),
**Hooks** (where upstream's files are touched) and **Checks**.

## Building

| Target | What it makes |
|---|---|
| `make arcs` | the card image, `out/arcs-sdcard.img` |
| `make check-arcs` | every check of what an ARC-S card carries |
| `make check-arcs-scripts` | plastron's own part of `check-arcs` |
| `make arcs-bootloader` | the bootloader region, built from source |
| `make arcs-bootloader-diag` | the same with extra bootstage marks, for timing; never shipped |
| `make release-arcs` | `RikuGame-v<version>-arcs.img.xz`, `-sources.tar`, `SHA256SUMS` and `BUILDINFO` |
| `make third-party-arcs` | the package list, on the card as `Licenses/plastron-packages.md` |

`make check-arcs` runs TortOS's `make check` and diatom's `make check-all` in
their checkouts (`TORTOS_SRC`, `DIATOM_SRC`), then `check-arcs-scripts`. It
passes before any card leaves the bench. `make arcs` doesn't run it, as it
builds in Docker.

- **Ours:** `buildroot/configs/arcs_defconfig`,
  `buildroot/board/arcs/tortos.config`.
- **Hooks:** `Makefile` (the targets above); `scripts/build.sh`
  (`FLAVOR=arcs` and its `tortos.config`, Buildroot's tarball checked by
  SHA-256); `buildroot/Config.in` and `buildroot/external.mk` (the two
  packages).
- **Checks:** `make check-arcs`.

## Kernel

kernel.org 7.3.5 with ROCKNIX's RK3566 patches, ROCKNIX's joypad driver
(`3-rocknix-joypad.patch`) and two patches of ours. ROCKNIX's config and our
delta make `linux.config` through `scripts/kernel-config.sh`. The Wi-Fi and
Bluetooth firmware and the regulatory database are built into the kernel.
The boot partition carries it LZ4-compressed, as `Image.lz4`.

- `4-arcs-joypad-declare-mode.patch`: the joypad declares `BTN_MODE`, so the
  MODE key adc-keys forwards to it isn't dropped.
- `5-arcs-thermal-staged-cooling.patch`: trips at 80 and 85 C in the ARC-S
  board file, and each trip from 70 C up its own range of CPU frequencies,
  so the CPU slows in steps before the SoC's 95 C reset. The GPU keeps the
  base tree's cooling.

- **Ours:** `buildroot/board/arcs/patches/linux`, `linux.config.rocknix`,
  `linux-arcs.config`, `linux.config`, `post-image.sh` (`Image.lz4`).
- **Hooks:** `scripts/kernel-config.sh` (any board by name);
  `buildroot/external.mk` (`CONFIG_EXTRA_FIRMWARE_DIR`, for the ARC-S's
  kernel config only).
- **Checks:** none.

## Bootloader

U-Boot v2026.01, built from source as ROCKNIX 20260901 builds it for the
RK3566, with ROCKNIX's patches and the Brick's LZ4 decoder patch
(`0010-lz4-decoder-at-speed`). Rockchip's BL31 and DDR init are prebuilt
blobs from rkbin at a pinned commit, checked by SHA-256. The built region is
committed, and every image carries that copy. `arcs-boottime`, built beside
it, prints on the device the seconds from power-on to the kernel's start.

- **Ours:** `scripts/build-arcs-bootloader.sh`, `buildroot/board/arcs/u-boot/`,
  `buildroot/board/arcs/bootloader/` (the region, `SHA256SUMS`,
  `region.sha256`), `scripts/arcs-boottime.c`.
- **Hooks:** `Makefile` (`arcs-bootloader`, `arcs-bootloader-diag`);
  `scripts/release.sh` (its sources in the release tar).
- **Checks:** `post-image.sh` checks the committed files against
  `SHA256SUMS` and the assembled region against `region.sha256`.

## Card layout

Boot, a squashfs root, a state partition (Bluetooth bonds and headset
volumes, as on the Brick), and the `TORTOS` exFAT data partition, made at
first boot. The root's partition UUID is fixed, as `extlinux.conf` mounts it
by that. `scripts/arcs-card-layout.sh` gives the layout to the update and
deploy scripts.

- **Ours:** `buildroot/board/arcs/genimage.cfg`, `extlinux.conf`,
  `post-image.sh`, `rootfs-overlay/etc/init.d/datapart`,
  `scripts/arcs-card-layout.sh`.
- **Hooks:** none.
- **Checks:** `scripts/arcs-card-layout-check.sh`,
  `scripts/datapart-check.sh`.

## The system's scripts

In `buildroot/board/arcs/rootfs-overlay`:

| Script | What it does |
|---|---|
| `S01governor` | performance until the splash ends, then ondemand, as on the Brick and the Pixel 2 |
| `S40usbgadget` | USB networking over the DC port (CDC NCM), as on the Pixel 2 |
| `S45sound` | the speaker at a sane volume at boot |
| `S50batlog`, `batlog` | the battery logger, only while `batlog/batlog.on` is on the boot partition |
| `S99bootdone` | records when init finished |
| `bluetooth` | Bluetooth through the kernel's H5 bind and rfkill; rebinds a chip left bound with no `hci0` |
| `wpa_supplicant` | Wi-Fi on and off, as on the Brick |
| `datapart` | the data partition and card 2 (below); keeps RCU grace periods expedited after boot, as on the Brick |
| `adckeys-hold` | holds adc-keys open, so the MODE key reaches the joypad |
| `default.script.d/ntp` | one NTP sync on each Wi-Fi lease, written to the hardware clock |

- **Ours:** `buildroot/board/arcs/rootfs-overlay`, `post-build.sh`.
- **Hooks:** none.
- **Checks:** `scripts/bluetooth-check.sh` (the daemons' PID files),
  `scripts/datapart-check.sh`.

## Battery lights

`batleds` lights amber while charging, red flashing when the battery is low,
green otherwise. `inittab` keeps it running while the system is up.

- **Ours:** `buildroot/package/batleds`, `rootfs-overlay/etc/inittab`,
  `tortos-overlay/etc/inittab`.
- **Hooks:** `buildroot/Config.in`, `buildroot/external.mk`.
- **Checks:** none.

## Sound

The RK817 is named in `asound.conf`, as HDMI is card 0. A USB DAC is card 2,
mixed behind a software volume, as on the Pixel 2. The speaker's amplifier
hangs off the headphone outputs, so `jackswitch` switches the speaker on and
off rather than the outputs' mux.

- **Ours:** `rootfs-overlay/etc/asound.conf`, `S45sound`,
  `scripts/alsa-conf-check.c`.
- **Hooks:** `buildroot/package/jackswitch` (the speaker switch);
  `docker/Dockerfile` (`libasound2-dev`, for the check).
- **Checks:** `post-build.sh` builds `alsa-conf-check.c` and fails the build
  when alsa-lib can't parse the configuration or a named PCM is missing.

## TortOS, diatom and the picture

TortOS and diatom are built for the `arcs` device: TortOS's
`src/device/arcs.c` and diatom's `port/arcs.c`, with the Pixel 2's libraries,
Mesa's Panfrost for the Mali-G52, and SDL2_ttf for diatom's performance
overlay. TortOS's About shows its commit; the ARC-S carries no updater, as no
release feed carries its images, and gets `btplayer`, as the Brick does.

- **Ours:** none.
- **Hooks:** `package/tortos` (`BR2_PACKAGE_TORTOS_DEVICE`, the commit, no
  updater, `btplayer`, `dbus`); `package/diatom` (the port by name, `sdl2_ttf`);
  `package/mesa3d-px2` (built for the ARC-S too).
- **Checks:** none.

## Boot splash

TortOS's boot animation, turned for the ARC-S's portrait panel and drawn on
HDMI beside it.

- **Ours:** `buildroot/package/splash/frames-arcs.bin`.
- **Hooks:** `scripts/make-splash-frames.py` (`--arcs`); `package/splash`
  (`splash.mk`, `src/splash.c`).
- **Checks:** none.

## TortOS updates within a version

plastron's `/etc/init.d/tortos`, shared with the Pixel 2 and the Brick,
copies the image's TortOS onto the card only when the card has none or an
older version. On the ARC-S a rebuilt TortOS or diatom with the same version
reaches the card too: `post-build.sh` hashes the image's `TortOS/` folder
into `TortOS/BUILD`, and `tortos-stamp`, run just before it, removes the
card's `launch.sh` when the versions match and the stamps don't, so the
shared script copies TortOS as onto a card with none. Only TortOS's own files
are copied. When the card lacks room for the rebuilt copy (`SIZE_KB`, the
payload in 32 KB clusters from `post-build.sh`, less what the card's copy
takes, plus 8 MB), the card keeps its TortOS and the kernel log says why.

- **Ours:** `post-build.sh`, `tortos-overlay/etc/init.d/tortos-stamp`.
- **Hooks:** none.
- **Checks:** none.

## The second SD card

The second slot is optional. A games card in it at boot (exFAT or FAT32, one
partition) is mounted at `/mnt/SDCARD2`, and each of its folders named in
`/etc/arcs-card2.conf` (`Roms`, `Bios`, `Music`, `Audiobooks`, `Overlays`,
`Saves`, `.userdata/shared`) that it has is bind-mounted over the system
card's, so TortOS and diatom see the same paths. `.userdata/arcs`, this
device's settings, stays on the system card. Without a card 2 nothing
changes.

- Card 2 is never formatted. It gets the same dirty-flag repair as the system
  card (`fsck.exfat`, or `fsck.fat` for FAT32), and nothing else is written.
- A system card in slot 2 is refused before any repair or read-write mount:
  a plastron card, more than one partition, a boot partition's label, or a
  boot partition's files. The reason goes to the kernel log and
  `.userdata/arcs/logs/card2.log`.
- The binds go on all or none: on a failure, those made are undone, last
  first.
- Saves and states written to the system card while card 2 was out are
  reported there too, from a background scan off the boot's path.
- At shutdown the binds come off first, then card 2, then the system card.

Moving data is deliberate. `card2-migrate` copies folders from the system
card to card 2: a dry run unless given `--copy`, and never overwriting unless
given `--newer` (card 2's older copy is moved aside first). TortOS's
`library.db` is SQLite in WAL mode, so it is never copied as files:
`card2-libmerge` merges it row by row (play sessions added, favourites and
achievements unioned, settings keeping card 2's), after saving both whole to
`.userdata/arcs/library-merge-*`.

- **Ours:** `rootfs-overlay/etc/init.d/datapart`,
  `rootfs-overlay/etc/arcs-card2.conf`, `rootfs-overlay/usr/sbin/card2-migrate`,
  `buildroot/package/card2-libmerge`.
- **Hooks:** `buildroot/Config.in`, `buildroot/external.mk`.
- **Checks:** `scripts/datapart-check.sh`, `scripts/card2-migrate-check.sh`,
  `scripts/card2-libmerge-check.sh` (on `scripts/fixtures/tortos-library-schema.sql`).

## Cards and boot files on a running device

| Script | What it does |
|---|---|
| `scripts/update-arcs-card.sh` | updates a card in the PC from a finished build, keeping its data partition; reads everything back past the page cache; `--verify` compares a card again, writing nothing |
| `scripts/deploy-arcs-boot.sh` | puts a new kernel and boot files on the device over SSH; `arcs-boot-swap.sh` undoes it on failure |
| `scripts/deploy-arcs-bootloader.sh` | writes a bootloader region over SSH, the old one saved on card 1 (`arcs-bootloader-write.sh` runs on the device) |
| `scripts/write-arcs-bootloader.sh` | writes a bootloader region to a card in the PC |

- **Ours:** the scripts above, `scripts/arcs-card-layout.sh`.
- **Hooks:** none.
- **Checks:** `scripts/deploy-arcs-boot-check.sh`,
  `scripts/arcs-bootloader-write-check.sh`,
  `scripts/arcs-card-layout-check.sh`,
  `scripts/update-arcs-card-check.sh`.

## Looks and overlays

The shipped Looks, `Sharp`, `Scanlines`, `LCD Grid` and `Modern`, and the
overlays for the panel and for HDMI (`overlays/HDMI`) go on the card with
TortOS, the overlays as its `Overlays` folder. A card's
`.userdata/arcs/looks` takes other Looks, for trying; those are in no
repository or image.

- **Ours:** `buildroot/board/arcs/looks`, `buildroot/board/arcs/overlays`,
  `post-build.sh`.
- **Hooks:** none.
- **Checks:** none.

## Release builds

`make release-arcs` builds `RikuGame-v<version>-arcs.img.xz` and its sources
tar, our bootloader's sources in it, only from clean trees at `arc-s`
(`RELEASE_ANY=1` for a trial), with `SHA256SUMS` and a `BUILDINFO` of the
three trees' commits and the cores' SHA-256s, in `out/release-arcs`.
`board/arcs/release.config` leaves out
the bring-up tools (evtest, kmscube, aplay, speaker-test), and `post-build.sh`
with `PLASTRON_RELEASE` leaves out the SSH key, dropbear's start and the
battery logger. The USB gadget stays, for Down To The Wire. Every image
carries, in the card's `Licenses`, the package list and plastron's,
diatom's, TortOS's and Realtek's notices.

- **Ours:** `buildroot/board/arcs/release.config`,
  `buildroot/board/arcs/third-party-packages.md`, `post-build.sh`,
  `scripts/release-arcs-trees.sh` (the trees' check and `BUILDINFO`).
- **Hooks:** `Makefile` (`release-arcs`, `third-party-arcs`);
  `scripts/release.sh` (the `arcs` device, the RikuGame name, the
  bootloader's sources); `scripts/build.sh` (a release's `release.config`);
  `scripts/third-party.py` (the device's name; TortOS, diatom and plastron
  listed from RikuGame's forks, on `arc-s`).
- **Checks:** `scripts/release.sh`, as for upstream's devices, refuses a
  release whose package list differs from `third-party-packages.md`, or
  whose image has `/root/.ssh` or dropbear's start script.
  `scripts/release-arcs-trees-check.sh`.

## Markers

Every change to one of upstream's files carries a `RikuGame` marker: a
`RikuGame:` comment over a block, a trailing `RikuGame` on a changed line, or
a marker line just above lines that can't carry a comment. Files wholly ours
carry none.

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
changes were written by AI coding agents (Anthropic's Claude, via Claude
Code), working under my direction. I chose the approach, made the design
decisions, and tested every change on real hardware, but I did not write the
code by hand, and it has not been reviewed line by line by an experienced
developer.

RikuGame is an unofficial personal port. It is not affiliated with or
endorsed by Eric Reinsmidt (TortOS, diatom, plastron), the ROCKNIX team, or
Anbernic. Please don't report RikuGame problems to them; their projects
aren't responsible for changes made here.

## Credits

plastron is Eric Reinsmidt's (https://github.com/ericreinsmidt/plastron). The
ARC-S's kernel config, patches and bootloader come from ROCKNIX and its
contributors (and JELOS before them); each patch keeps its author's headers.
`THIRD-PARTY.md` (its "Anbernic RG ARC-S" section) has the licenses and
sources, and TortOS's `CREDITS.md` names every patch author and upstream
project.

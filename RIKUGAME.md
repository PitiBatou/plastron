# RikuGame: plastron on the Anbernic RG ARC-S

This is the `arc-s` branch of plastron, part of RikuGame (陸亀, "tortoise"), a
port of TortOS, diatom and plastron to the Anbernic RG ARC-S (Rockchip
RK3566). It adds a third device beside the GKD Pixel 2 and the TrimUI Brick.
It is based on upstream's `main` at b897f7c.

This file maps where the branch differs from upstream, for merging.
[DECISIONS.md](DECISIONS.md) holds the reasons and measurements behind each
choice.

## How the branch is laid out

- **The device:** `buildroot/configs/arcs_defconfig` and
  `buildroot/board/arcs/`, wholly ours.
- **Its packages:** `buildroot/package/batleds` (the lights) and
  `buildroot/package/card2-libmerge`.
- **Its scripts:** the `scripts/arcs-*`, `scripts/*-arcs-*` and
  `scripts/card2-*` files, each with its own check.
- **Upstream's files:** every change carries a `RikuGame` marker.

## Building

| Target | What it makes |
|---|---|
| `make arcs` | the card image |
| `make check-arcs` | every check of what an ARC-S card carries (below) |
| `make arcs-bootloader` | the bootloader region, built from source |
| `make release-arcs` | `RikuGame-v<version>-arcs.img.xz` and `-sources.tar` |
| `make third-party-arcs` | the package list, on the card as `Licenses/plastron-packages.md` |

`make check-arcs` runs TortOS's `make check` and diatom's `make check-all` in
their checkouts (`TORTOS_SRC`, `DIATOM_SRC`), plastron's own script checks,
and the marker check. It passes before any card leaves the bench. `make arcs`
doesn't run it, as it builds in Docker.

## The board

- **Kernel:** kernel.org 7.3.5 with ROCKNIX's RK3566 patches
  (`board/arcs/patches/linux`). ROCKNIX's config (`linux.config.rocknix`)
  and our delta (`linux-arcs.config`) make `linux.config` through
  `scripts/kernel-config.sh`. The kernel boots LZ4-compressed
  (`Image.lz4`, made by `post-image.sh`).
- **CPU cooling in stages:** `5-arcs-thermal-staged-cooling.patch` adds
  trips at 80 and 85 C to the ARC-S board file and gives each trip from
  70 C up its own range of CPU frequencies, so the CPU slows in steps
  before the SoC's 95 C reset. The GPU keeps the base tree's cooling.
- **Bootloader:** U-Boot and TF-A built from source as ROCKNIX builds them,
  Rockchip's DDR and miniloader blobs from rkbin pinned by SHA-256
  (`scripts/build-arcs-bootloader.sh`, `board/arcs/u-boot/`). U-Boot
  carries the Brick's LZ4 decoder patch (`0010-lz4-decoder-at-speed`).
  `board/arcs/bootloader/` holds the built region and its hashes.
- **Card layout:** boot, a squashfs root, a state partition, and the
  `TORTOS` exFAT data partition made at first boot (`genimage.cfg`,
  `datapart`). `scripts/arcs-card-layout.sh` gives the layout to the update
  and deploy scripts.
- **Release builds:** `board/arcs/release.config` leaves out the bring-up
  tools (evtest, kmscube, aplay, speaker-test), and `post-build.sh` with
  `PLASTRON_RELEASE` leaves out the SSH key, dropbear's start and the
  battery logger. The USB gadget stays, for Down To The Wire.

## The system's scripts

In `board/arcs/rootfs-overlay`:

| Script | What it does |
|---|---|
| `S01governor` | performance until the splash ends, then ondemand, as on the Brick and the Pixel 2 |
| `S02rcu` | keeps RCU grace periods expedited after boot, as on the Brick |
| `S40usbgadget` | USB networking over the DC port (CDC NCM), as on the Pixel 2 |
| `S45sound` | the speaker at a sane volume at boot |
| `S50batlog`, `batlog` | the battery logger, only while `batlog/batlog.on` is on the boot partition |
| `S99bootdone` | records when init finished |
| `bluetooth` | Bluetooth through the kernel's H5 bind and rfkill; rebinds a chip left bound with no `hci0` |
| `wpa_supplicant` | Wi-Fi on and off, as on the Brick |
| `datapart` | the data partition and card 2 (below) |
| `adckeys-hold` | holds adc-keys open, so the MODE key reaches the joypad |
| `default.script.d/ntp` | one NTP sync on each Wi-Fi lease, written to the hardware clock |

The lights are `batleds`: amber while charging, red flashing when the
battery is low, green otherwise. It runs only while the system is up.

## TortOS updates within a version

plastron's `/etc/init.d/tortos`, shared with the Pixel 2 and the Brick,
copies the image's TortOS onto the card only when the card has none or an
older version. On the ARC-S a rebuilt TortOS or diatom with the same version
reaches the card too:

- `post-build.sh` hashes the image's `TortOS/` folder into `TortOS/BUILD`.
- `/etc/init.d/tortos-stamp` (`board/arcs/tortos-overlay`), run just before
  it, removes the card's `launch.sh` when the versions match and the stamps
  don't, so the shared script copies TortOS as onto a card with none.

Only TortOS's own files are copied.

## The second SD card

The second slot is optional. A games card in it at boot (exFAT or FAT32, one
partition) is mounted at `/mnt/SDCARD2`, and each of its folders `Roms`,
`Bios`, `Music`, `Audiobooks`, `Overlays`, `Saves` and `.userdata/shared`
that it has is bind-mounted over the system card's, so TortOS and diatom see
the same paths. `.userdata/arcs`, this device's settings, stays on the system
card. Without a card 2 nothing changes. The folder list is
`/etc/arcs-card2.conf`; the rest is in `etc/init.d/datapart`:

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

Moving data is deliberate. `card2-migrate` (`usr/sbin/`) copies folders from
the system card to card 2: a dry run unless given `--copy`, and never
overwriting unless given `--newer` (card 2's older copy is moved aside
first). TortOS's `library.db` is SQLite in WAL mode, so it is never copied as
files: `card2-libmerge` merges it row by row (play sessions added,
favourites and achievements unioned, settings keeping card 2's), after
saving both whole to `.userdata/arcs/library-merge-*`.

## Cards and boot files on a running device

| Script | What it does |
|---|---|
| `scripts/update-arcs-card.sh` | updates a card in the PC, keeping its data partition; reads everything back past the page cache |
| `scripts/deploy-arcs-boot.sh` | puts a new kernel and boot files on the device over SSH; `arcs-boot-swap.sh` undoes it on failure |
| `scripts/deploy-arcs-bootloader.sh` | writes a bootloader region over SSH, the old one saved on card 1 (`arcs-bootloader-write.sh` runs on the device) |
| `scripts/write-arcs-bootloader.sh` | writes a bootloader region to a card in the PC |

## Shaders

The shipped Looks, `Sharp`, `Scanlines`, `LCD Grid` and `Modern`, are in
`board/arcs/looks`. The workspace's `workbench/looks/arcs-looks.py` (outside
the repos) turns other single-pass RetroArch shaders into files for a card's
`.userdata/arcs/looks`, for trying; those are in no repository or image.

## Changes to upstream's files

| File | Change |
|---|---|
| `Makefile` | the targets above |
| `scripts/build.sh` | `FLAVOR=arcs`; Buildroot's tarball checked by SHA-256; a release's `release.config` |
| `scripts/release.sh` | the `arcs` device: our bootloader's sources in the tar, the RikuGame name |
| `scripts/kernel-config.sh` | any board by name |
| `scripts/third-party.py` | the device's name |
| `scripts/make-splash-frames.py`, `package/splash` | `--arcs`: the splash on the ARC-S's panel, turned, and on HDMI |
| `package/tortos` | `BR2_PACKAGE_TORTOS_DEVICE`, the `arcs` device, its commit for About, no updater, Bluetooth |
| `package/diatom` | `port/arcs.c` with the Pixel 2's libraries, and SDL2_ttf for its performance overlay |
| `package/mesa3d-px2` | built for the ARC-S too |
| `package/jackswitch` | the ARC-S's speaker switch: its amplifier hangs off the headphone outputs |
| `Config.in`, `external.mk` | the ARC-S's packages; its Wi-Fi firmware and the regulatory database |
| `docker/Dockerfile` | `libasound2-dev`, for the ALSA config check in `post-build.sh` |

## Markers

Every change to one of upstream's files carries a `RikuGame` marker: a
`RikuGame:` comment over a block, a trailing `RikuGame` on a changed line, or
a marker line just above lines that can't carry a comment. Files wholly ours
carry none. `make check-arcs` checks this against the merge base with
`origin/main` (`scripts/rikugame-marks.py`).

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
sources, and the RikuGame workspace's `CREDITS.md` names every patch author
and upstream project.

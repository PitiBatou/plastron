# RikuGame: plastron on the Anbernic RG ARC-S

This is the `arc-s` branch of plastron, part of RikuGame (陸亀,
"tortoise"), a port of TortOS, diatom and plastron to the Anbernic RG ARC-S
(Rockchip RK3566). It adds a third device beside the GKD Pixel 2 and the
TrimUI Brick: `buildroot/configs/arcs_defconfig`, `buildroot/board/arcs/`
(kernel config and patches, the bootloader built as ROCKNIX builds it, the
card layout, the system's scripts), and `scripts/update-arcs-card.sh` and
`scripts/deploy-arcs-boot.sh`. `make arcs` builds its card image.

Why the ARC-S code is the way it is, with the measurements and sources behind
each choice, is in [DECISIONS.md](DECISIONS.md).

## Checks before a card leaves the bench

`make check-arcs` runs TortOS's `make check` and diatom's `make check-all` in
their checkouts (`TORTOS_SRC`, `DIATOM_SRC`): every check of the two programs a
card carries, diatom's integration tests against a freshly built desktop binary,
and the comparison of the two copies of `arcs_pads.h`. Run it, and have it pass,
before building a card for anyone else; `make arcs` doesn't run it, as it builds
in Docker.

## Trying shaders

The workspace's `workbench/looks/arcs-looks.py` (outside the repos) turns
third-party single-pass RetroArch shaders into files for a card's
`.userdata/arcs/looks`, where diatom loads them and TortOS's Shader row lists them.
Those shipped (Sharp, Scanlines, LCD Grid, Modern) are in `buildroot/board/arcs/looks`;
the rest are in no repository or image. (The blind test's script and R2/L2 hotkey
are gone.)

## TortOS updates within a version

plastron's `/etc/init.d/tortos` (shared with the Pixel 2 and the Brick)
copies the image's TortOS onto the card only when the card has none or an
older version. On the ARC-S, a rebuilt TortOS or diatom with the same
version reaches the card too: `board/arcs/post-build.sh` hashes the image's
`TortOS/` folder into `TortOS/BUILD`, and `/etc/init.d/tortos-stamp`
(`board/arcs/tortos-overlay`, run just before it) removes the card's
`launch.sh` when the versions match and the stamps don't, so the shared
script copies TortOS as onto a card with none. Only TortOS's own files are
copied; other versions are left to the shared script's rule.

## The second SD card

The ARC-S's second slot is optional. A games card in it at boot (exFAT or
FAT32, one partition) is mounted at `/mnt/SDCARD2`, and each of its folders
`Roms`, `Bios`, `Music`, `Audiobooks`, `Overlays`, `Saves` and
`.userdata/shared` that it has (by exact name) is bind-mounted over the
system card's, so TortOS and diatom see the same paths and need no
changes. `.userdata/arcs` (this device's settings) stays on the system card.
Without a card 2 nothing changes. All of it is in
`buildroot/board/arcs/rootfs-overlay/etc/init.d/datapart`:

- Card 2 is never formatted or written by datapart beyond the same
  dirty-flag repair as the system card (`fsck.exfat`, or `fsck.fat` from
  dosfstools for FAT32).
- A system card in slot 2 is refused before any repair or read-write mount:
  a plastron card, more than one partition, a boot partition's label, or a
  boot partition's files seen in a read-only look. The reason goes to the
  kernel log and `.userdata/arcs/logs/card2.log`.
- Saves and states written to the system card while card 2 was out are
  reported there too (a background scan, off the boot's path).
- At shutdown the binds come off first, then card 2, then the system card.

Moving data is deliberate: `card2-migrate` (`usr/sbin/`) copies folders
from the system card to card 2, a dry run unless given `--copy`, never
overwriting unless `--newer` is given (card 2's older copy is moved aside
first). TortOS's `library.db` is a SQLite database in WAL mode, so it is
never copied as files: `card2-libmerge` (`buildroot/package/card2-libmerge`,
C on the image's sqlite) merges it row by row, play sessions added,
favourites and achievements unioned (sent over pending), settings keeping
card 2's, after saving both whole to `.userdata/arcs/library-merge-*`.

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

plastron is Eric Reinsmidt's (https://github.com/ericreinsmidt/plastron).
The ARC-S's kernel config, patches and bootloader come from ROCKNIX and its
contributors (and JELOS before them); each patch keeps its author's headers.
`THIRD-PARTY.md` (its "Anbernic RG ARC-S" section) has the licenses and
sources, and the RikuGame workspace's `CREDITS.md` names every patch author
and upstream project.

## Markers

Every change to one of upstream's files carries a `RikuGame` marker: a
`RikuGame:` comment over a block, a trailing `RikuGame` on a changed line, or a
marker line just above lines that can't carry a comment. Files that are wholly
ours carry none. `make check-arcs` checks this against `origin/main` (`scripts/rikugame-marks.py`).

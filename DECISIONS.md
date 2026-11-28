# Decisions: plastron on the RG ARC-S

Why the ARC-S system is the way it is, with the measurement or source behind
each choice. RIKUGAME.md maps where we differ from upstream; RECORDS.md
(outside the repos) keeps the full dated history.

## Data partition (datapart)

- **A dirty exFAT volume is repaired before mounting.** Linux keeps the flag
  as persistent: one bad power-off had every later boot warn that the card
  needed fsck, after shutdowns that unmounted fine (2026-10-02).
- **The games partition is named `tortos` only once formatted:** named
  first, a first boot cut during mkfs.exfat left a `tortos` partition with
  no filesystem, which every later boot found, could not mount and never
  formatted (review 2026-11-28, B4). It is `tortos-new` until then, and the
  device formats nothing named `tortos`.
- **Card 2 must have one partition:** a ROCKNIX card in slot 2 was taken
  for a games card (2026-11-02).
- **Card 2's warning runs off the boot's path:** 0.16-0.18 s with cold
  caches (2026-11-02).
- **Card 2 is looked for after the boot card**, allowing for the slot's
  800 ms card-detect delay.
- **The card reads ahead 2 MB at a time, not 128 KB:** 40-90 ms off TortOS's
  start.
- **The kernel's random numbers are seeded from the last boot,** so TortOS
  needn't wait a few hundred milliseconds for them as it sets up its video
  (2026-10-23).
- **A clean card 2 is mounted once:** looked at read-only, then remounted
  read-write where it is, its dirty flag read before either. Unmounting it
  and mounting it again was part of the 0.28 s card 2 took on the boot of
  2026-11-25; a dirty card still takes the old way round its check. Not yet
  timed on the device.
- **Unmounting waits for programs that run from the card:** diatom took 280
  ms to go, past init's 200 ms before umount -a (2026-10-02). Tried every
  50 ms, up to 3 s.

## Bluetooth

- **Bluetooth off removes hci0.** With hci0 left, TortOS asked bluetoothctl,
  which waits for a bluetoothd that isn't coming: the menu stalled 6 s a
  refresh (2026-11-01).
- **bluetoothd waits for D-Bus's socket.** It gave up at once with "Unable to
  get on D-Bus" at boot (2026-11-02).
- **The radio is switched by the rfkill whose type is bluetooth,** not by
  number: rfkill0 may be the Wi-Fi's, the same chip's other half.
- **A bind the chip doesn't answer is retried.** After off and on the chip was
  bound with no hci0 and no firmware loaded (2026-11-11).

## Battery lights (batleds)

- **The low-battery floor is 3.35 V.** Logged 2026-10-31 over a 4.6 h
  discharge at about 590 mA: the RK817 read 3.51 V at 22% (it reads under
  load), the device tree puts 10% at about 3.42 V and 5% at 3.38 V. At 3.5 V
  the light came on at about 20%. 3.35 V is some 2-3% left, so it only
  catches a charge counter gone wrong.

## Kernel

- **kernel.org 7.3.5** 2026-11-23, ROCKNIX's RK3566 kernel since 10f56a0b,
  with its config. The RK3568 OTP patches are in mainline. 7.1.2's rtw88
  dropped the RTL8821CS's Wi-Fi link about every 27 s, and moving QoS null
  frames back to the data path kept it up; 7.3.5's rtw88 still sends them
  down the management path, unpatched, and held the link: 60 pings of 60
  over five minutes, one access point, nothing in the log. The patched
  build held too, with a Bluetooth headset and a pad on at once, and was
  dropped for the smaller divergence.
- **External controllers (OTG host) built in** 2026-11-07: +610 KB, +640 KB
  RAM, +54 ms boot.
- **CPU cooling in stages** 2026-11-15: under four busy cores the SoC gains
  about 5 C a second (52 to 89 C in 7 s) and twice reached the 95 C reset.
  The base tree maps cooling to its 70 C trip only; step_wise, polling every
  100 ms, steps back on any dip of the sensor's ~0.55 C readings, so the cap
  wandered near 1.4-1.6 GHz while the heat climbed. The tree has no
  dynamic-power-coefficient, so power_allocator would need invented numbers.
  Ranges per trip (70 C: 1.8-1.416 GHz, 75 C: 1.416-1.104, 80 C:
  1.104-0.816, 85 C: 0.816 down) hold three minutes of the same load at
  73-77 C and 1.104-1.416 GHz.

## Boot

Power-on to the shelf went from 7.95 s to about 6.0-6.1 s (2026-11-14),
one change per test card, each timed over cold boots.

- **An LZ4 kernel, unpacked by the Brick's U-Boot LZ4 patch (0010):**
  before the kernel 3.08 s, then 2.75 s with LZ4 alone, then 2.43 s with
  the patch, three cold boots each (2026-11-13).
- **RCU grace periods stay expedited after boot (datapart, before its
  mounts, as the Brick's init does; in rcS until 2026-11-28, after TortOS
  had started):** TortOS's
  controller setup to its first frame 240 ms, then 130 ms (2026-11-13).
- **The kernel trimmed** (IPv6, full kallsyms, 32-bit support, unused
  drivers): Image 19.06 MB to 17.25 MB, Image.lz4 9.97 MB to 8.82 MB,
  before the kernel 2.43 s to 2.33 s (2026-11-14). The VT and fbcon (the
  arcs-verbose console) and -Os are trade-offs, not tried.
- **U-Boot's time,** by `make arcs-bootloader-diag` (2026-11-14): 0.39 s
  before its clock, 0.285 s device scan, 0.405 s more before relocation
  with the data cache off, 0.279 s bootflow scan to extlinux, 0.738 s to
  read the kernel (11.9 MB/s). The 0.405 s stays unexplained: marks inside
  board_init_f don't boot. A faster read needs UHS in U-Boot's dw_mmc
  (1.8 V, tuning): parked.
- **TortOS's start line ends in `&`:** when a rebuilt TortOS is copied onto
  the card first (17 s), init waited on that line with no USB link and no
  way in; a boot stuck there showed only the splash (2026-11-25). BusyBox
  1.37's init runs the line through sh, goes on at once, and the job and
  its children outlive that shell (run in a container, as PID 1).
- **A rebuilt TortOS isn't copied onto a card too full for it:**
  tortos-stamp removes launch.sh before the copy, so one that can't fit
  left no TortOS at all. The payload's size in 32 KB clusters, less what
  the card's copy takes, plus 8 MB, must be free.
- **Not taken:** a direct `sysboot` command, 0.01 s (the scan's time is the
  card's reads, not the search); SDL's shaders on first use (the Brick's
  patch), video setup 82-85 ms against 86-87, as Mesa's shader cache on the
  card already covers it; a squashfs sort list, 20-30 ms on the Brick.
- **The console's takeover deferred, parked** (`CONFIG_FRAMEBUFFER_CONSOLE_DEFERRED_TAKEOVER`,
  2026-11-28): fbcon's mode-set holds the boot 0.60 s (DRM ready at 0.556 s, the console at
  1.16 s, init at 1.24 s, three cold boots alike), and deferring it was to save about 0.5 s.
  The first cold boot with it stopped on the splash, then went black, with no USB link and
  no new TortOS log: init never reached TortOS. The default entry's console is ttyS2 alone,
  so no text reached the screen to trigger the takeover; the panel's first power-on by the
  splash's own mode-set is the likelier fault. Rolled back from the PC (`Image.lz4.prev`).
  Retrying needs a boot that keeps its log when it hangs.

## Looks

- **Modern is Hyllian's ddt:** 4.9 ms a frame at 720p and 10.2 ms at
  1080p. xBRZ freescale took 7.3 and 15.6 ms, OmniScale 24 ms at 720p
  (panel only), MMPX 530 ms on the Mali (2026-11-07).
- **No Hyllian CRT:** crt-hyllian and crt-hyllian-curvature don't compile
  as GLSL ES 1.00 (array constructors), crt-hyllian-3d takes 24 ms at
  720p, and his newer CRTs are slang-only and multi-pass, which diatom
  doesn't run. crt-hyllian-fast (4.5 ms at 720p, 9.4 at 1080p) and
  crt-nobody (8.2, 17.8) were tried on the device, not shipped.

## HDMI overlays

- **Watomsk's 1920x1080 set, for 720p too,** scaled by 2/3: smooth art
  scales, and grids come from the shader. His 1334x750 set isn't used.
- **Black variants only,** for OLED TVs.

## Power

- **ondemand after the splash:** Dragon Ball: Advanced Adventure drew 668 mA
  at 60 C against performance's 879 mA at 71 C; SNES, Sega CD, 32X,
  PlayStation and arcade held full speed (2026-11-05 and 06).

- **batlog looks for `batlog.on` read-only:** mounted read-write for the
  look, every development boot wrote the FAT's dirty flag to the boot
  partition, twice; the system card stopped answering inside such a write
  once (2026-11-25, "Card stuck being busy", lost sync page write on
  mmcblk1p1's block 0).

## USB

- **NCM, not ECM** (2026-10-06): Windows has a driver only for NCM.
- **The gadget follows the cable's power:** the PHY powered off a few seconds
  after a boot with no cable, and a computer plugged in later got "device
  descriptor read/64, error -110" (2026-11-02).
- **USB storage stays off:** the ARC-S has two SD slots, and USB storage is
  for the Brick.

## Sound

- **asound.conf is checked at build** (scripts/alsa-conf-check.c): pcm.hdmi
  clashed with alsa.conf's own hdmi alias and alsa-lib dropped the whole
  configuration (2026-11-01).
- **USB DAC as card 2** (2026-11-07), as on the Pixel 2.

## Library merge (card2-libmerge)

library.db is SQLite in WAL mode: copying one card's -wal beside the other's
database would replay its pages onto the wrong file, so it is merged row by
row by key (TortOS's src/db.c, stats.c, cheevos.c, favorites.c, platform.c,
main.c):

| Key | Rule |
|---|---|
| `sess.<start>.<clock>.<tag>\t<file>` | play sessions: added; the same key on both is one session, the longer kept |
| `fav.<tag>\t<file>` | favourites: added |
| `chv.<game>.<id>` | achievements, "s" sent or "p" pending: added, "s" wins over "p" |
| `museart.<dir>`, the games table | added; a different one keeps card 2's |
| `coreopt.*`, `turbo.*`, anything else | added; a different one keeps card 2's, and each difference is listed |

Card 1's database is only read; both are saved whole (VACUUM INTO) before a
write. scripts/card2-libmerge-check.sh tests these rules on TortOS's schema.

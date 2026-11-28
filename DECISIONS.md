# Decisions: plastron on the RG ARC-S

Why the ARC-S system is the way it is, with the measurement or source behind
each choice. [RIKUGAME.md](RIKUGAME.md) maps where the branch differs from
upstream.

## Data partition (datapart)

- **A dirty exFAT volume is repaired before mounting.** Linux keeps the flag
  as persistent: after one bad power-off, every later boot warns that the
  card needs fsck, even after shutdowns that unmount it fine.
- **The games partition is named `tortos` only once formatted.** It is
  `tortos-new` until then, and the device formats nothing named `tortos`.
  Named first, a first boot cut during mkfs.exfat leaves a `tortos`
  partition with no filesystem, which every later boot finds, cannot mount
  and never formats.
- **Card 2 must have one partition:** a ROCKNIX card in slot 2 is otherwise
  taken for a games card.
- **Card 2's warning runs off the boot's path:** the scan takes 0.16-0.18 s
  with cold caches.
- **Card 2 is looked for after the boot card**, allowing for the slot's
  800 ms card-detect delay.
- **The card reads ahead 2 MB at a time, not 128 KB:** 40-90 ms off TortOS's
  start.
- **The kernel's random numbers are seeded from the last boot,** so TortOS
  doesn't wait a few hundred milliseconds for them as it sets up its video.
- **A clean card 2 is mounted once:** looked at read-only, then remounted
  read-write where it is, its dirty flag read before either. Unmounting it
  and mounting it again is part of the 0.28 s card 2 costs a boot. A dirty
  card is unmounted for its check and mounted again.
- **Unmounting waits for programs that run from the card:** diatom takes
  280 ms to go, past init's 200 ms before `umount -a`. The unmount is
  retried every 50 ms, up to 3 s.

## Bluetooth

- **Bluetooth off removes hci0.** With hci0 left, TortOS queries
  bluetoothctl, which waits for a bluetoothd that isn't coming: the menu
  stalls 6 s a refresh.
- **bluetoothd waits for D-Bus's socket.** Started before it, bluetoothd
  gives up at once with "Unable to get on D-Bus".
- **The radio is switched by the rfkill whose type is bluetooth,** not by
  number: rfkill0 may be the Wi-Fi's, the same chip's other half.
- **A bind the chip doesn't answer is retried.** Off and on can leave the
  chip bound with no hci0 and no firmware loaded.

## Battery lights (batleds)

- **The low-battery floor is 3.35 V.** Over a logged 4.6 h discharge at
  about 590 mA, the RK817 reads 3.51 V at 22% (it reads under load); the
  device tree puts 10% at about 3.42 V and 5% at 3.38 V. A 3.5 V floor
  lights at about 20%. 3.35 V is some 2-3% left, so the floor only catches
  a charge counter gone wrong.

## Kernel

- **kernel.org 7.3.5,** the version ROCKNIX builds for the RK3566 at
  10f56a0b, with its config. The RK3568 OTP patches are in mainline.
- **rtw88 is unpatched.** 7.3.5's rtw88 sends QoS null frames down the
  management path and holds the RTL8821CS's Wi-Fi link: 60 pings of 60 over
  five minutes, one access point, nothing in the log. Not taken: a patch
  moving those frames to the data path. 7.1.2 needs it (its link drops
  about every 27 s without); on 7.3.5 the patched build holds as well, with
  a Bluetooth headset and a pad on at once, so the smaller divergence wins.
- **External controllers (OTG host) are built in:** +610 KB, +640 KB RAM,
  +54 ms boot.
- **CPU cooling in stages.** Under four busy cores the SoC gains about 5 C
  a second (52 to 89 C in 7 s) and can reach the 95 C reset. The base tree
  maps cooling to its 70 C trip only; step_wise, polling every 100 ms,
  steps back on any dip of the sensor's ~0.55 C readings, so the cap
  wanders near 1.4-1.6 GHz while the heat climbs. The tree has no
  dynamic-power-coefficient, so power_allocator would need invented
  numbers. Ranges per trip (70 C: 1.8-1.416 GHz, 75 C: 1.416-1.104, 80 C:
  1.104-0.816, 85 C: 0.816 down) hold three minutes of the same load at
  73-77 C and 1.104-1.416 GHz.

## Boot

Power-on to the shelf takes about 6.0-6.1 s, against 7.95 s without the
choices below. Each is timed over cold boots, one change per test card.

- **An LZ4 kernel, unpacked by the Brick's U-Boot LZ4 patch (0010).** Time
  before the kernel, three cold boots each: 3.08 s without either, 2.75 s
  with LZ4 alone, 2.43 s with the patch.
- **RCU grace periods stay expedited after boot,** set by datapart before
  its mounts, as the Brick's init does: TortOS's controller setup to its
  first frame takes 130 ms, against 240 ms.
- **The kernel is trimmed** (IPv6, full kallsyms, 32-bit support, unused
  drivers): Image 17.25 MB against 19.06 MB, Image.lz4 8.82 MB against
  9.97 MB, 2.33 s before the kernel against 2.43 s. Not taken, as trade-offs:
  dropping the VT and fbcon (the arcs-verbose console), and -Os.
- **U-Boot's time,** by `make arcs-bootloader-diag`: 0.39 s before its
  clock, 0.285 s device scan, 0.405 s more before relocation with the data
  cache off, 0.279 s bootflow scan to extlinux, 0.738 s to read the kernel
  (11.9 MB/s). The 0.405 s is unexplained: marks inside board_init_f don't
  boot. A faster read needs UHS in U-Boot's dw_mmc (1.8 V signalling and
  tuning), not taken.
- **TortOS's start line ends in `&`.** When a rebuilt TortOS is copied onto
  the card first (17 s), init would wait on that line with no USB link and
  no way in, and a boot stuck there shows only the splash. BusyBox 1.37's
  init runs the line through sh and goes on at once; the job and its
  children outlive that shell (checked in a container, as PID 1).
- **A rebuilt TortOS isn't copied onto a card too full for it:**
  tortos-stamp removes launch.sh before the copy, so a copy that can't fit
  would leave no TortOS at all. The payload's size in 32 KB clusters, less
  what the card's copy takes, plus 8 MB, must be free.
- **Not taken:** a direct `sysboot` command, 0.01 s (the scan's time is the
  card's reads, not the search); SDL's shaders on first use (the Brick's
  patch), video setup 82-85 ms against 86-87, as Mesa's shader cache on the
  card already covers it; a squashfs sort list, 20-30 ms on the Brick.
- **Not taken: the console's takeover deferred**
  (`CONFIG_FRAMEBUFFER_CONSOLE_DEFERRED_TAKEOVER`). fbcon's mode-set holds
  the boot 0.60 s (DRM ready at 0.556 s, the console at 1.16 s, init at
  1.24 s, three cold boots alike), and deferring it would save about 0.5 s.
  A cold boot with it stops on the splash, then goes black, with no USB
  link and no TortOS log: init never reaches TortOS. The default entry's
  console is ttyS2 alone, so no text reaches the screen to trigger the
  takeover; the panel's first power-on by the splash's own mode-set is the
  likelier fault. A retry needs a boot that keeps its log when it hangs.

## Looks

- **Modern is Hyllian's ddt:** 4.9 ms a frame at 720p and 10.2 ms at
  1080p. Not taken: xBRZ freescale, 7.3 and 15.6 ms; OmniScale, 24 ms at
  720p (panel only); MMPX, 530 ms on the Mali.
- **No Hyllian CRT:** crt-hyllian and crt-hyllian-curvature don't compile
  as GLSL ES 1.00 (array constructors), crt-hyllian-3d takes 24 ms at
  720p, and his newer CRTs are slang-only and multi-pass, which diatom
  doesn't run. Not taken: crt-hyllian-fast (4.5 ms at 720p, 9.4 at 1080p)
  and crt-nobody (8.2, 17.8), both running on the device.

## HDMI overlays

- **Watomsk's 1920x1080 set, for 720p too,** scaled by 2/3: smooth art
  scales, and grids come from the shader. His 1334x750 set isn't used.
- **Black variants only,** for OLED TVs.

## Power

- **ondemand after the splash:** Dragon Ball: Advanced Adventure draws
  668 mA at 60 C against performance's 879 mA at 71 C; SNES, Sega CD, 32X,
  PlayStation and arcade hold full speed.
- **batlog looks for `batlog.on` read-only.** Mounted read-write for the
  look, every development boot writes the FAT's dirty flag to the boot
  partition, twice, and the system card can stop answering inside such a
  write ("Card stuck being busy", a lost sync page write on mmcblk1p1's
  block 0).

## USB

- **NCM, not ECM:** Windows has a driver only for NCM.
- **The gadget follows the cable's power.** The PHY powers itself off a
  few seconds after a boot with no cable, and a computer plugged in later
  otherwise gets "device descriptor read/64, error -110".
- **USB storage stays off:** the ARC-S has two SD slots, and USB storage is
  for the Brick.

## Sound

- **asound.conf is checked at build** (`scripts/alsa-conf-check.c`): a
  `pcm.hdmi` clashes with alsa.conf's own hdmi alias, and alsa-lib then
  drops the whole configuration.
- **A USB DAC is card 2,** as on the Pixel 2.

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
write. `scripts/card2-libmerge-check.sh` tests these rules on TortOS's schema.

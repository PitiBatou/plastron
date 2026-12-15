# Decisions: plastron on the RG ARC-S

This file says why the ARC-S system is the way it is. Each choice comes with
the measurement or the source behind it. [RIKUGAME.md](RIKUGAME.md) maps
where the branch differs from upstream.

## Data partition (datapart)

- **A dirty exFAT volume is repaired before mounting.** Linux keeps the
  dirty flag once it is set. After one bad power-off, every later boot warns
  that the card needs fsck. That holds even after shutdowns that unmount the
  card fine.
- **The games partition is named `tortos` only once formatted.** It is
  `tortos-new` until then, and the device formats nothing named `tortos`.
  Naming it first is unsafe. A first boot cut during mkfs.exfat would leave
  a `tortos` partition with no filesystem. Every later boot would find it,
  fail to mount it and never format it.
- **Card 2 must have one partition.** Otherwise a ROCKNIX card in slot 2 is
  taken for a games card.
- **Card 2's warning runs off the boot's path.** The scan takes 0.16-0.18 s
  with cold caches.
- **Card 2 is looked for after the boot card.** This allows for the slot's
  800 ms card-detect delay.
- **The card reads ahead 2 MB at a time, not 128 KB.** This takes 40-90 ms
  off TortOS's start.
- **The kernel's random numbers are seeded from the last boot.** Without the
  seed, TortOS waits a few hundred milliseconds for them as it sets up its
  video.
- **A clean card 2 is mounted once.** Its dirty flag is read first. The card
  is then looked at read-only, and remounted read-write where it is.
  Unmounting it and mounting it again is part of the 0.28 s that card 2
  costs a boot. A dirty card is unmounted for its check and mounted again.
- **Unmounting waits for programs that run from the card.** diatom takes
  280 ms to go. init waits only 200 ms before `umount -a`. The unmount is
  therefore retried every 50 ms, for up to 3 s.

## Bluetooth

- **Bluetooth off removes hci0.** With hci0 left, TortOS queries
  bluetoothctl. bluetoothctl then waits for a bluetoothd that isn't coming,
  and the menu stalls 6 s at each refresh.
- **bluetoothd waits for D-Bus's socket.** Started before the socket is
  there, bluetoothd gives up at once with "Unable to get on D-Bus".
- **The radio is switched by the rfkill whose type is bluetooth,** not by
  number. rfkill0 may be the Wi-Fi's, which is the same chip's other half.
- **A bind the chip doesn't answer is retried.** Off and on can leave the
  chip bound with no hci0 and no firmware loaded.

## Battery lights (batleds)

- **The low-battery floor is 3.35 V.** It only catches a charge counter gone
  wrong. The numbers behind it:
  - A discharge was logged over 4.6 h at about 590 mA. In it, the RK817
    reads 3.51 V at 22%. It reads under load.
  - The device tree puts 10% at about 3.42 V and 5% at 3.38 V.
  - A 3.5 V floor lights at about 20%.
  - 3.35 V is some 2-3% left.

## Kernel

- **kernel.org 7.3.5.** This is the version ROCKNIX builds for the RK3566 at
  10f56a0b, and its config is used. The RK3568 OTP patches are in mainline.
- **rtw88 is unpatched.** 7.3.5's rtw88 sends QoS null frames down the
  management path, and it holds the RTL8821CS's Wi-Fi link. The test: 60
  pings of 60 over five minutes, on one access point, with nothing in the
  log.

  Not taken: a patch that moves those frames to the data path. 7.1.2 needs
  it: without it, the link drops about every 27 s. On 7.3.5 the patched
  build holds as well, with a Bluetooth headset and a pad on at once. The
  two builds hold alike, so the smaller divergence wins.
- **External controllers (OTG host) are built in.** The cost is +610 KB,
  +640 KB RAM and +54 ms boot.
- **CPU cooling in stages.** Under four busy cores the SoC gains about 5 C
  a second (52 to 89 C in 7 s). It can reach the 95 C reset.

  The base tree maps cooling to its 70 C trip only. step_wise polls every
  100 ms. The sensor reads in steps of about 0.55 C, and step_wise steps
  back on any dip of a reading. The cap therefore wanders near 1.4-1.6 GHz
  while the heat climbs.

  power_allocator is not used. The tree has no dynamic-power-coefficient,
  so it would need invented numbers.

  Each trip has its own range instead:

  | Trip | CPU frequency range |
  |---|---|
  | 70 C | 1.8-1.416 GHz |
  | 75 C | 1.416-1.104 GHz |
  | 80 C | 1.104-0.816 GHz |
  | 85 C | 0.816 GHz down |

  These ranges hold three minutes of the same load at 73-77 C and
  1.104-1.416 GHz.

## Boot

Power-on to the shelf takes about 6.0-6.1 s. Without the choices below it
takes 7.95 s. Each choice is timed over cold boots, with one change per test
card.

- **An LZ4 kernel, unpacked by the Brick's U-Boot LZ4 patch (0010).** Time
  before the kernel, over three cold boots each:
  - 3.08 s without either,
  - 2.75 s with LZ4 alone,
  - 2.43 s with the patch.
- **RCU grace periods stay expedited after boot.** datapart sets this before
  its mounts, as the Brick's init does. TortOS's controller setup to its
  first frame then takes 130 ms, against 240 ms.
- **The kernel is trimmed.** IPv6, full kallsyms, 32-bit support and unused
  drivers are out. The result:
  - Image: 17.25 MB, against 19.06 MB.
  - Image.lz4: 8.82 MB, against 9.97 MB.
  - Time before the kernel: 2.33 s, against 2.43 s.

  Two further trims are not taken, as trade-offs: dropping the VT and fbcon
  (the arcs-verbose console), and -Os.
- **U-Boot's time,** by `make arcs-bootloader-diag`:
  - 0.39 s before its clock,
  - 0.285 s device scan,
  - 0.405 s more before relocation, with the data cache off,
  - 0.279 s bootflow scan to extlinux,
  - 0.738 s to read the kernel (11.9 MB/s).

  The 0.405 s is unexplained: marks inside board_init_f don't boot.
  Rockchip's SD controller halves its input clock, so the read is at
  25 MHz. A patch that asks for twice the rate is in the README's Plans.
- **TortOS's start line ends in `&`.** When a rebuilt TortOS is copied
  onto the card first, the copy takes 17 s. Without the `&`, init would wait
  on that line, with no USB link and no way in. A boot stuck there shows only the
  splash. BusyBox 1.37's init runs the line through sh and goes on at once.
  The job and its children outlive that shell. This is checked in a
  container, as PID 1.
- **A rebuilt TortOS isn't copied onto a card too full for it.**
  tortos-stamp removes launch.sh before the copy, so a copy that can't fit
  would leave no TortOS at all. The room that must be free is the payload's
  size in 32 KB clusters, less what the card's copy takes, plus 8 MB.
- **Not taken:**
  - A direct `sysboot` command: 0.01 s. The scan's time is the card's
    reads, not the search.
  - SDL's shaders on first use (the Brick's patch): video setup takes
    82-85 ms, against 86-87. Mesa's shader cache on the card already covers
    it.
  - A squashfs sort list: 20-30 ms on the Brick.
- **Not taken: the console's takeover deferred**
  (`CONFIG_FRAMEBUFFER_CONSOLE_DEFERRED_TAKEOVER`). fbcon's mode-set holds
  the boot 0.60 s: DRM is ready at 0.556 s, the console at 1.16 s and init
  at 1.24 s, alike over three cold boots. Deferring it would save about
  0.5 s.

  A cold boot with it stops on the splash, then goes black. There is no USB
  link and no TortOS log: init never reaches TortOS.

  The default entry's console is ttyS2 alone, so no text reaches the screen
  to trigger the takeover. The likelier fault is the panel's first power-on
  by the splash's own mode-set.

  A retry needs a boot that keeps its log when it hangs.

## Looks

- **Modern is Hyllian's ddt.** It takes 4.9 ms a frame at 720p and 10.2 ms
  at 1080p. Not taken:
  - xBRZ freescale: 7.3 and 15.6 ms.
  - OmniScale: 24 ms at 720p (panel only).
  - MMPX: 530 ms on the Mali.
- **No Hyllian CRT.**
  - crt-hyllian and crt-hyllian-curvature don't compile as GLSL ES 1.00
    (array constructors).
  - crt-hyllian-3d takes 24 ms at 720p.
  - His newer CRTs are slang-only and multi-pass, which diatom doesn't run.

  Not taken, though both run on the device:
  - crt-hyllian-fast: 4.5 ms at 720p, 9.4 at 1080p.
  - crt-nobody: 8.2 and 17.8.

## HDMI overlays

- **Watomsk's 1920x1080 set, for 720p too.** At 720p it is scaled by 2/3.
  Smooth art scales, and grids come from the shader. His 1334x750 set isn't
  used.
- **Black variants only,** for OLED TVs.

## Power

- **ondemand after the splash.** Under ondemand, Dragon Ball: Advanced
  Adventure draws 668 mA at 60 C. Under performance it draws 879 mA at 71 C. SNES, Sega CD,
  32X, PlayStation and arcade hold full speed.
- **batlog looks for `batlog.on` read-only.** A read-write mount for the
  look costs two writes on every development boot: the FAT's dirty flag is
  written to the boot partition twice. The system card can stop answering
  inside such a write. The kernel log then has "Card stuck being busy", and
  a lost sync page write on mmcblk1p1's block 0.

## USB

- **NCM, not ECM.** Windows has a driver only for NCM.
- **The gadget follows the cable's power.** The PHY powers itself off a
  few seconds after a boot with no cable. Without this, a computer
  plugged in later gets "device descriptor read/64, error -110".
- **USB storage stays off.** The ARC-S has two SD slots, and USB storage is
  for the Brick.

## Sound

- **asound.conf is checked at build** (`scripts/alsa-conf-check.c`). A
  `pcm.hdmi` clashes with alsa.conf's own hdmi alias. alsa-lib then drops
  the whole configuration.
- **A USB DAC is card 2,** as on the Pixel 2.

## Library merge (card2-libmerge)

library.db is SQLite in WAL mode. Copying one card's -wal beside the other
card's database would replay its pages onto the wrong file. The database is
therefore merged row by row, by key. The keys come from TortOS's src/db.c,
stats.c, cheevos.c, favorites.c, platform.c and main.c.

| Key | Rule |
|---|---|
| `sess.<start>.<clock>.<tag>\t<file>` | Play sessions: added. The same key on both cards is one session, and the longer is kept. |
| `fav.<tag>\t<file>` | Favourites: added. |
| `chv.<game>.<id>` | Achievements, "s" sent or "p" pending: added. "s" wins over "p". |
| `museart.<dir>`, the games table | Added. Where the two differ, card 2's is kept. |
| `coreopt.*`, `turbo.*`, anything else | Added. Where the two differ, card 2's is kept, and each difference is listed. |

Card 1's database is only read. Both databases are saved whole (VACUUM INTO)
before a write. `scripts/card2-libmerge-check.sh` tests these rules on
TortOS's schema.

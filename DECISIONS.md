# Decisions: plastron on the RG ARC-S

Why the ARC-S system is the way it is, with the measurement or source behind
each choice. RIKUGAME.md maps where we differ from upstream; RECORDS.md
(outside the repos) keeps the full dated history.

## Data partition (datapart)

- **A dirty exFAT volume is repaired before mounting.** Linux keeps the flag
  as persistent: one bad power-off had every later boot warn that the card
  needed fsck, after shutdowns that unmounted fine (2026-10-02).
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

## Power

- **ondemand after the splash:** Dragon Ball: Advanced Adventure drew 668 mA
  at 60 C against performance's 879 mA at 71 C; SNES, Sega CD, 32X,
  PlayStation and arcade held full speed (2026-11-05 and 06).

## USB

- **NCM, not ECM** (2026-10-06): Windows has a driver only for NCM.
- **The gadget follows the cable's power:** the PHY powered off a few seconds
  after a boot with no cable, and a computer plugged in later got "device
  descriptor read/64, error -110" (2026-11-02).

## Sound

- **asound.conf is checked at build** (scripts/alsa-conf-check.c): pcm.hdmi
  clashed with alsa.conf's own hdmi alias and alsa-lib dropped the whole
  configuration (2026-11-01).
- **USB DAC as card 2** (2026-11-07), as on the Pixel 2.

- **USB storage stays off:** the ARC-S has two SD slots, and USB storage is
  for the Brick.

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

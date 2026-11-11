# Decisions: plastron on the RG ARC-S

Why the ARC-S system is the way it is, with the measurement or source behind
each choice. RIKUGAME.md maps where we differ from upstream; RECORDS.md
(outside the repos) keeps the full dated history.

## Data partition (datapart)

- **A dirty exFAT volume is repaired before mounting.** Linux keeps the flag
  as persistent: one bad power-off had every later boot warn that the card
  needed fsck, after shutdowns that unmounted fine (2026-10-02).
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

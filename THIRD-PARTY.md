# Third-party notices

plastron's own code (its build scripts, board files, init scripts, packages
and patches written for it) is licensed under the GNU General Public License,
version 3 or later; see `LICENSE`. It was MIT until 2026-10-25. Patches to the
kernel and U-Boot are under their GPL, as the code they change is.

The images plastron builds carry a great deal that isn't plastron's: the
Linux kernel, boot loaders, Buildroot's system and the libraries TortOS runs
on, and on the TrimUI Brick two closed parts. They keep their own licenses.
This file says what they are and where they come from, credits the projects
plastron builds on even where no license asks for it, and points to the full
package lists. A release's `TortOS-v<version>-<device>-sources.tar` carries
the license texts and sources of everything in its image.

On a card, these notices are in the `Licenses` folder, beside TortOS's and
Diatom's.

## All devices

- **Buildroot** 2026.02.3 (GPL-2.0-or-later), https://buildroot.org: builds
  each system, its compiler and every package in it.
- **The packages in each image**, with their versions, licenses and where
  they come from: `buildroot/board/px2/third-party-packages.md` for the GKD
  Pixel 2 and `buildroot/board/brick/third-party-packages.md` for the TrimUI
  Brick, made from Buildroot's own manifest of a release build
  (`scripts/third-party.py`); `buildroot/board/arcs/third-party-packages.md`
  for the Anbernic RG ARC-S (`make third-party-arcs`). Among them: glibc,
  BusyBox, SDL2 with
  SDL2_image and SDL2_ttf, FFmpeg, ALSA, curl, OpenSSL, SQLite, zlib, libpng,
  exfatprogs, wpa_supplicant, and on the Brick and the RG ARC-S BlueZ and
  bluez-alsa; on the RG ARC-S also dosfstools' fsck.fat (GPL-3.0+), for a
  FAT32 second card.
- **Josefin Sans** (SIL Open Font License 1.1), by Santiago Orozco: the boot
  splash's lettering is drawn from it (`scripts/make-logo.py`).

## GKD Pixel 2

- **Linux** 7.1.2 (GPL-2.0), https://kernel.org, with patches from
  **ROCKNIX** (https://rocknix.org) for the RK3326 and its handhelds: the
  panel, the joypad, the battery, USB and the PX30S changes
  (`buildroot/board/px2/patches/linux`, the ones whose names start
  `1-` to `5-`). The rest are plastron's.
- **The device tree**, `rk3326s-gkd-pixel2.dts` (GPL-2.0-or-later or MIT),
  reconstructed from GameKiddy's own device tree for the Pixel 2 in the
  layout ROCKNIX's RK3326 boards use, on Rockchip's `rk3326.dtsi`.
- **U-Boot** v2025.10 (GPL-2.0-or-later), https://u-boot.org, built the way
  ROCKNIX builds it for the RK3326, with ROCKNIX's patch and plastron's
  (`buildroot/board/px2/u-boot`).
- **Trusted Firmware-A** at 5103554 (BSD-3-Clause),
  https://www.trustedfirmware.org: its BL31.
- **Rockchip's rkbin** at 74213af (Rockchip's binary license),
  https://github.com/rockchip-linux/rkbin: the DDR init
  (`rk3326_ddr_333MHz_v2.11.bin`) and miniloader
  (`rk3326_miniloader_v1.40.bin`), which start the Pixel 2 before U-Boot.
  Closed, and redistributed as rkbin allows. Its packing tools run only at
  build time.
- **Mesa** (MIT and others), https://mesa3d.org: OpenGL ES for the Mali GPU,
  through Panfrost.

## TrimUI Brick

- **Linux** 4.9.191 (GPL-2.0) as Allwinner made it for the A133, from
  **Creality's** Sonic Pad SDK (https://github.com/CrealityTech/sonic_pad_os
  at 7f37a7f, `lichee/linux-4.9`), less 11 closed binaries the Brick never
  builds. It carries Allwinner's drivers, **X-Powers'** drivers for the
  AXP2202 power chip, **XRadio's** XR829 Wi-Fi and Bluetooth drivers, and
  **Imagination Technologies'** GPU kernel driver (dual MIT and GPL-2.0).
- **plastron's patches** to it (`buildroot/board/brick/linux/patches`),
  which bring in mainline Linux's exFAT driver (Samsung, GPL-2.0) and the
  SDK's AXP2202 charger driver, among the Brick's own changes.
- **The device tree**, `buildroot/board/brick/dts`: **Allwinner's** A133
  device tree as it came on the Brick, decompiled and cut down to what
  plastron uses, with Allwinner's names for its parts.
- **U-Boot** at 5e3b01c (GPL-2.0-or-later), https://u-boot.org, with
  plastron's patches for the A133 and the Brick
  (`buildroot/board/brick/u-boot/patches`).
- **Trusted Firmware-A** at 5103554 (BSD-3-Clause),
  https://www.trustedfirmware.org: its BL31.
- **Two closed parts**, in the image and nowhere else, not distributed on
  their own, and not covered by plastron's license:
  - **Imagination Technologies'** PowerVR DDK 1.11@5516664 userspace
    libraries and firmware for the GE8300 GPU (OpenGL ES, EGL), under
    Imagination's terms, as Allwinner ships them for the A133.
  - **XRadio's** firmware for the XR829 Wi-Fi and Bluetooth chip, with no
    license stated.

  Both as Creality's Sonic Pad SDK has them.

## Anbernic RG ARC-S

An ARC-S release's sources are `RikuGame-v<version>-arcs-sources.tar`.

- **Linux** 7.3.5 (GPL-2.0), https://kernel.org, the version ROCKNIX
  builds for the RK3566 at 10f56a0b, with patches from **ROCKNIX**
  (https://rocknix.org) and its contributors
  (`buildroot/board/arcs/patches/linux`): 20 from ROCKNIX's tree (its
  `packages/linux/patches/mainline` and `devices/RK3566/patches/linux` at
  20260901, `packages/linux/patches/7.3` at 10f56a0b), each with its
  author's headers as ROCKNIX has them, by Chris Morgan, sydarn, spycat88,
  Paul Reioux, brooksytech, ab0tj, Sparticuz and Danil Zagoskin; three
  carry no author in ROCKNIX's tree either. Seven are changed, and their
  headers say how: six rebased so they apply without fuzz (Buildroot
  applies with none; the patched source is identical) and one with a
  smaller memory reserve. Then ROCKNIX's joypad driver, `rocknix-joypad`
  (GPL-2.0-or-later, https://github.com/ROCKNIX/rocknix-joypad at
  3bc3ef6), as the Pixel 2 carries it, and two patches of plastron's.
- **The device tree**: mainline Linux's `rk3566-anbernic-rg-arc-s.dts`,
  `rk3566-anbernic-rg-arc.dtsi` and `rk3566-anbernic-rgxx3.dtsi`
  (GPL-2.0-or-later or MIT), by Chris Morgan and others, as ROCKNIX's
  patches change them.
- **The kernel config**: ROCKNIX's for the RK3566
  (`devices/RK3566/linux/linux.aarch64.conf`), which
  `scripts/kernel-config.sh` starts from.
- **The bootloader**, `buildroot/board/arcs/bootloader`: built here by
  `make arcs-bootloader` (`scripts/build-arcs-bootloader.sh`) as ROCKNIX 20260901
  builds its RK3566 one: **U-Boot** v2026.01 (GPL-2.0-or-later),
  https://u-boot.org, with ROCKNIX's three patches
  (`buildroot/board/arcs/u-boot/patches`; one by Chris Morgan, two carrying no
  author in ROCKNIX's tree) and plastron's LZ4 decoder patch from the TrimUI
  Brick (`0010-lz4-decoder-at-speed.patch`),
  `buildroot/board/arcs/u-boot/arcs.config`, and
  `sources/`, U-Boot's `rk3566-anbernic-rg353p-u-boot.dtsi` adapted to the ARC-S,
  same license; and from **Rockchip's rkbin** (Rockchip's binary license,
  https://github.com/rockchip-linux/rkbin) the BL31 (`rk3568_bl31_v1.45.elf`) and
  the DDR init (`rk3568_ddr_1056MHz_v1.23.bin`), closed and redistributed as rkbin
  allows, at the commit ROCKNIX pins.
- **Firmware built into the kernel**: Realtek's firmware for the RTL8821CS's
  Wi-Fi (`rtw88/rtw8821c_fw.bin`) and Bluetooth (`rtl_bt/rtl8821cs_fw.bin`
  and its config, `rtl_bt/rtl8821cs_config.bin`, which linux-firmware makes
  a link to `rtl8761b_config.bin`), from **linux-firmware**
  (https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git),
  all under Realtek's license, `LICENCE.rtlwifi_firmware.txt`, which the
  card's Licenses folder carries as `Realtek-rtlwifi-firmware.txt`; and the regulatory database
  (`regulatory.db` and its signature, from **wireless-regdb**, ISC).
- **Mesa** (MIT and others), https://mesa3d.org: OpenGL ES for the Mali
  GPU, through Panfrost, as on the Pixel 2.

## Files in this repository that aren't plastron's

```
  buildroot/board/arcs/looks/Sharp.glsl
                   Sharp-Shimmerless-Shader's sharp-shimmerless by zadpos
                   (Woohyun-Kang), public domain / CC0, from
                   github.com/Woohyun-Kang/Sharp-Shimmerless-Shader at 2a74e7a.

  buildroot/board/arcs/looks/Scanlines.glsl, buildroot/board/arcs/looks/LCD Grid.glsl
                   zfast_crt and zfast_lcd by Greg Hogan (SoltanGris42),
                   GPL-2.0-or-later, from github.com/libretro/glsl-shaders at
                   1aaabbe, made single files by the workspace's workbench/looks/arcs-looks.py.

  buildroot/board/arcs/looks/Modern.glsl
                   ddt (Diagonal Detection Technique) by Hyllian, MIT, from
                   github.com/libretro/glsl-shaders at 1aaabbe, made a single
                   file by the workspace's workbench/looks/arcs-looks.py.

  buildroot/board/arcs/overlays/ (frames in the workspace's shelf-art/overlays/frames/)
                   Overlay images for the ARC-S's 640x480 panel, from:
                   - ourigen's Perfect Overlays, after 1playerinsertcoin's
                     grids, with bezels by mugwomp93 and drkhrse:
                     https://github.com/ourigen/perfect_overlays
                   - drkhrse's bezels ("Not for commercial use"):
                     https://github.com/drkhrse/drkhrse_miyoo_bezels
                   - mugwomp93's NGPC grid (NGPC_mugwomp93.zip):
                     https://github.com/mugwomp93/muOS_Customization
                   - 1playerinsertcoin's Perfect GG LCD mask, from the Reddit
                     post "I made a Sega Game Gear overlay" (r/MiyooMini, 2024):
                     https://www.reddit.com/r/MiyooMini/comments/199wwsw/i_made_a_sega_game_gear_overlay/
                   The Int. versions and the Game Gear and Neo Geo Pocket ones
                   are combined by the workspace's shelf-art/overlays/graft.py.
                   No license stated by any of them; shipped with credit.
                   Each image's .txt names its authors and, in url=, the
                   original files.

  buildroot/board/arcs/overlays/HDMI/
                   Borders for a TV, 1920x1080, by Watomsk, their black
                   variants, renamed: https://github.com/Watomsk/Overlays
                   NGP/ and NGPC/ are mugwomp93's frames, scaled to 1440x1080
                   and centred:
                   https://github.com/mugwomp93/1024x768_overlays (NGP_NGPC)
                   GG/ is ours, flat after a Retroid Pocket 5's, made by the
                   workspace's shelf-art/gg-hdmi (which keeps the script, the
                   SVGs and the font with its license), from:
                   - Wikimedia Commons' Game Gear (US/JP) and SEGA logos,
                     public domain as text logos and Sega's trademarks:
                     https://commons.wikimedia.org/wiki/File:Game_gear_us-jp_logo.svg
                     https://commons.wikimedia.org/wiki/File:SEGA_logo_(no_R_mark).svg
                   - Poppins Medium, SIL OFL 1.1:
                     https://github.com/google/fonts/tree/main/ofl/poppins
                   - Watomsk's power LED and POWER label, copied as is from
                     his GBC overlay (shelf-art/gg-hdmi/add-led.py).
                   No license stated by Watomsk or mugwomp93; shipped with
                   credit. Each image's .txt names its source and, in url=,
                   where it came from.

  buildroot/board/px2/patches/linux/
                   Patches to the Linux kernel, from ROCKNIX and from
                   kernel.org, and our own. GPL-2.0, as the kernel is.

  buildroot/board/px2/dts/
                   The Pixel 2 device tree, from ROCKNIX, (c) GameKiddy and
                   Rockchip. GPL-2.0+ OR MIT, as each file states.

  buildroot/board/px2/linux.config.rocknix
                   ROCKNIX's kernel config for the RK3326, which
                   scripts/kernel-config.sh starts from.

  buildroot/board/px2/u-boot/
                   Patches and sources for U-Boot, from ROCKNIX and
                   Hardkernel, and our own. GPL-2.0+, as U-Boot is.

  buildroot/board/px2/bootloader/
                   The Pixel 2's bootloader, made by make bootloader: our
                   U-Boot (GPL-2.0+) and TF-A's BL31 (BSD-3-Clause), both
                   built from source, with Rockchip's prebuilt DDR init and
                   miniloader, redistributed unmodified under Rockchip's
                   terms (github.com/rockchip-linux/rkbin, the commit
                   scripts/build-bootloader.sh pins).

  buildroot/board/brick/linux/patches/
                   Patches to Allwinner's Linux 4.9, our own, bringing in
                   mainline Linux's exFAT driver and the SDK's AXP2202
                   charger driver. GPL-2.0, as the kernel is.

  buildroot/board/brick/dts/
                   The Brick's device tree: Allwinner's A133 device tree as
                   it came on the Brick, decompiled and cut down. GPL-2.0,
                   as the kernel is.

  buildroot/board/brick/u-boot/patches/
                   Patches to U-Boot for the A133 and the Brick, our own.
                   GPL-2.0+, as U-Boot is.

  buildroot/board/brick/bootloader/
                   The Brick's boot loader, made by make brick-bootloader:
                   our U-Boot (GPL-2.0+) and TF-A's BL31 (BSD-3-Clause),
                   both built from source.

  buildroot/board/arcs/patches/linux/
                   Patches to the Linux kernel, from ROCKNIX and its
                   contributors (each with its author's headers), the
                   ROCKNIX joypad driver, and our own. Seven of ROCKNIX's
                   are changed, as their headers say. GPL-2.0, as the
                   kernel is.

  buildroot/board/arcs/linux.config.rocknix
                   ROCKNIX's kernel config for the RK3566, which
                   scripts/kernel-config.sh starts from.

  buildroot/board/arcs/bootloader/
                   The ARC-S's bootloader, made by make arcs-bootloader:
                   U-Boot v2026.01 (GPL-2.0+) built from source with
                   ROCKNIX's patches and plastron's LZ4 decoder patch from
                   the TrimUI Brick (board/arcs/u-boot/patches), and
                   Rockchip's prebuilt BL31 and DDR init from rkbin, the
                   commit scripts/build-arcs-bootloader.sh pins,
                   redistributed unmodified under Rockchip's terms.

  buildroot/package/splash/frames.bin
                   TortOS's boot animation, from TortOS. GPL-3.0-or-later.

  buildroot/package/splash/frames-arcs.bin
                   The same animation, turned for the ARC-S's portrait panel
                   by scripts/make-splash-frames.py --arcs. GPL-3.0-or-later.
```

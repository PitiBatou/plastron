#!/usr/bin/env python3
"""
Shaders for trying on the RG ARC-S, as files for the card: diatom's port/arcs.c
loads <name>.glsl from .userdata/arcs/looks, and TortOS's Look row lists them
under the name they have here. For testing only: they stay in the card's data,
never in a repository or an image, each with its own license header.

    scripts/arcs-looks.py GLSL_SHADERS CARLOSEFR OUT

GLSL_SHADERS is a clone of github.com/libretro/glsl-shaders, CARLOSEFR of
github.com/carlosefr/retroarch-shaders. Each file is the single-pass original
with its preset's parameters put in its #defines, after one line saying its
filter and mask: //look linear|nearest [mask]. A mask is <name>.mask, 2+2 bytes
of size, little-endian, then RGBA.

A look can change its original (subs: pairs of text and its replacement, each
found exactly once). local/looks/variants.py and local/looks/*.glsl.in (gitignored)
hold our own variants, written out with each set of values in CROSSES.
"""
import os
import re
import struct
import sys

from PIL import Image

# name, source tree, file, linear, preset's parameters, mask
LOOKS = [
    ("crt-tv-monitor", "c", "shaders/crt-easymode-fast.glsl", False,
     dict(SHARPNESS_H=0.8, MASK_STRENGTH=0.4, MASK_DOT_WIDTH=2.0, MASK_STAGGER=3.0,
          SCANLINE_STRENGTH=0.3, DILATION=0.0), None),
    ("crt-tv", "c", "shaders/crt-easymode-fast.glsl", False,
     dict(SHARPNESS_H=0.8, MASK_STRENGTH=0.4, SCANLINE_STRENGTH=0.5), None),
    ("crt-vga-trinitron-fast", "c", "shaders/sharp-shadowmask.glsl", True,
     dict(MASK_INTENSITY=0.15, MASK_TRINITRON=1.0), None),
    ("lcd3x", "l", "handheld/shaders/lcd3x.glsl", False, {}, None),
    ("zfast-lcd", "l", "handheld/shaders/zfast_lcd.glsl", True, {}, None),
    ("crt-1tap", "l", "crt/shaders/crt-Ntap/crt-1tap.glsl", True, {}, None),
    ("crt-pi", "l", "crt/shaders/crt-pi.glsl", True, {}, None),
    ("crt-pi-vertical", "l", "crt/shaders/crt-pi-vertical.glsl", True, {}, None),
    ("zfast-crt", "l", "crt/shaders/zfast_crt.glsl", True, {}, None),
    ("crt-gdv-mini", "l", "crt/shaders/crt-gdv-mini.glsl", True, {}, None),
    ("crt-potato-cool", "l", "crt/shaders/crt-potato/shader-files/crt-potato.glsl", False, {},
     "crt/shaders/crt-potato/resources/crt-potato-thin.png"),
    ("crt-potato-warm", "l", "crt/shaders/crt-potato/shader-files/crt-potato.glsl", False, {},
     "crt/shaders/crt-potato/resources/crt-potato-thick.png"),
    ("crt-potato-BVM", "l", "crt/shaders/crt-potato/shader-files/ultra-potato.glsl", False, {},
     "crt/shaders/crt-potato/resources/mask1.png"),
    # Upscalers for a "Modern" Filter, single pass (2026-11-07)
    ("mmpx", "l", "scalenx/shaders/mmpx.glsl", False, {}, None),
    ("xbrz-freescale", "l", "xbrz/shaders/xbrz-freescale.glsl", False, {}, None),
    ("omniscale", "l", "omniscale/shaders/omniscale.glsl", False, {}, None),
    ("xbr-lv2", "l", "xbr/shaders/xbr-lv2.glsl", False, {}, None),
    ("xbr-lv2-noblend", "l", "xbr/shaders/xbr-lv2-noblend.glsl", False, {}, None),
    ("xbr-lv3", "l", "xbr/shaders/xbr-lv3.glsl", False, {}, None),
    ("ddt", "l", "ddt/shaders/ddt.glsl", False, {}, None),
    ("sabr", "l", "sabr/shaders/sabr-v3.0.glsl", False, {}, None),
    # Hyllian's CRT shaders, single pass (2026-11-07)
    ("crt-hyllian", "l", "crt/shaders/hyllian/crt-hyllian.glsl", False, {}, None),
    ("crt-hyllian-fast", "l", "crt/shaders/hyllian/crt-hyllian-fast.glsl", False, {}, None),
    ("crt-hyllian-3d", "l", "crt/shaders/hyllian/crt-hyllian-3d.glsl", False, {}, None),
    ("crt-hyllian-curvature", "l", "crt/shaders/hyllian/crt-hyllian-curvature.glsl", False, {}, None),
    ("crt-nobody", "l", "crt/shaders/crt-nobody.glsl", False, {}, None),
]


# Our own variants, which hold shader text and so stay out of the repository:
# local/looks/variants.py (gitignored) adds to LOOKS and CROSSES, and LOCK is its
# whole-pixel scanline helper.
LOCK = ""
CROSSES = []
variants = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "local", "looks", "variants.py")
if os.path.exists(variants):
    with open(variants, encoding="utf-8") as f:
        exec(f.read())


def main():
    trees = {"l": sys.argv[1], "c": sys.argv[2]}
    out = sys.argv[3]
    os.makedirs(out, exist_ok=True)
    for name, tree, path, linear, params, mask, *subs in LOOKS:
        with open(os.path.join(trees[tree], path), encoding="utf-8") as f:
            text = f.read()
        for key, value in params.items():
            text, n = re.subn(r"(?m)^(\s*#define\s+%s\s+).*$" % key,
                              lambda m: m.group(1) + str(value), text)
            if not n:
                sys.exit("%s: no #define %s" % (name, key))
        for old, new in subs[0] if subs else []:
            if new.find("lock_") >= 0 and "lock_n()" not in text:
                at = text.rindex("void main")  # the fragment program's
                text = text[:at] + LOCK + text[at:]
            if text.count(old) != 1:
                sys.exit("%s: %d of %r" % (name, text.count(old), old))
            text = text.replace(old, new)
        text = re.sub(r"(?m)^\s*#version.*$", "", text)  # the loader says which
        head = "//look %s%s\n" % ("linear" if linear else "nearest", " mask" if mask else "")
        with open(os.path.join(out, name + ".glsl"), "w", encoding="utf-8") as f:
            f.write(head + text)
        if mask:
            img = Image.open(os.path.join(trees[tree], mask)).convert("RGBA")
            with open(os.path.join(out, name + ".mask"), "wb") as f:
                f.write(struct.pack("<HH", *img.size) + img.tobytes())
        print(name)
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "local", "looks")
    for name, source, values in CROSSES:
        path = os.path.join(here, source + ".glsl.in")
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            text = f.read().replace("@NAME@", name)
        for key, value in values.items():
            text = text.replace("@%s@" % key, str(value))
        with open(os.path.join(out, name + ".glsl"), "w", encoding="utf-8") as f:
            f.write(text)
        print(name)


main()

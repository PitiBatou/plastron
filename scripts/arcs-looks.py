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
    ("zfast_crt_geo", "l", "crt/shaders/zfast_crt_geo.glsl", True, {}, None),
    ("zfast_crt_geo_svideo", "l", "crt/shaders/zfast_crt_geo_svideo.glsl", True, {}, None),
    ("zfast_crt_nogeo", "l", "crt/shaders/zfast_crt_nogeo.glsl", True, {}, None),
    ("zfast_crt_nogeo_svideo", "l", "crt/shaders/zfast_crt_nogeo_svideo.glsl", True, {}, None),
    ("crt-gdv-mini", "l", "crt/shaders/crt-gdv-mini.glsl", True, {}, None),
    ("gdv-mini-scanlines", "l", "scanlines/shaders/gdv-mini-scanlines.glsl", False, {}, None),
    ("crt-potato-cool", "l", "crt/shaders/crt-potato/shader-files/crt-potato.glsl", False, {},
     "crt/shaders/crt-potato/resources/crt-potato-thin.png"),
    ("crt-potato-warm", "l", "crt/shaders/crt-potato/shader-files/crt-potato.glsl", False, {},
     "crt/shaders/crt-potato/resources/crt-potato-thick.png"),
    ("crt-potato-BVM", "l", "crt/shaders/crt-potato/shader-files/ultra-potato.glsl", False, {},
     "crt/shaders/crt-potato/resources/mask1.png"),
]


def main():
    trees = {"l": sys.argv[1], "c": sys.argv[2]}
    out = sys.argv[3]
    os.makedirs(out, exist_ok=True)
    for name, tree, path, linear, params, mask in LOOKS:
        with open(os.path.join(trees[tree], path), encoding="utf-8") as f:
            text = f.read()
        for key, value in params.items():
            text, n = re.subn(r"(?m)^(\s*#define\s+%s\s+).*$" % key,
                              lambda m: m.group(1) + str(value), text)
            if not n:
                sys.exit("%s: no #define %s" % (name, key))
        text = re.sub(r"(?m)^\s*#version.*$", "", text)  # the loader says which
        head = "//look %s%s\n" % ("linear" if linear else "nearest", " mask" if mask else "")
        with open(os.path.join(out, name + ".glsl"), "w", encoding="utf-8") as f:
            f.write(head + text)
        if mask:
            img = Image.open(os.path.join(trees[tree], mask)).convert("RGBA")
            with open(os.path.join(out, name + ".mask"), "wb") as f:
                f.write(struct.pack("<HH", *img.size) + img.tobytes())
        print(name)


main()

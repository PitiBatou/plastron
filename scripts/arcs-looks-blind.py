#!/usr/bin/env python3
"""
A blind test of the Looks: copies a folder from arcs-looks.py with the CRT
shaders under the names CRT01, CRT02 ..., in an order nobody chose, and turns on
diatom's R2/L2 keys with a .hotkey file. Zero-padded so the row sorts them in order.

    scripts/arcs-looks-blind.py LOOKS OUT KEY

KEY (JSON, {"CRT01": "crt-tv", ...}) says which is which. Kept once written, so
the names keep meaning the same thing across rebuilds; a look new since then gets
the next free number. Delete it for a new draw.
"""
import json
import os
import random
import shutil
import sys

KEEP = {"lcd3x", "zfast-lcd", "Sharp"}  # not CRTs: they keep their names

looks, out, keypath = sys.argv[1:]
names = sorted(f[:-5] for f in os.listdir(looks) if f.endswith(".glsl") and f[:-5] not in KEEP)
key = {}
if os.path.exists(keypath):
    with open(keypath, encoding="utf-8") as f:
        key = json.load(f)
new = [n for n in names if n not in key.values()]
random.SystemRandom().shuffle(new)
at = max((int(k[3:]) for k in key), default=0)
for n in new:
    at += 1
    key["CRT%02d" % at] = n
with open(keypath, "w", encoding="utf-8") as f:
    json.dump(key, f, indent=1)
shutil.rmtree(out, ignore_errors=True)
os.makedirs(out)
for blind, name in key.items():
    if name not in names:
        continue
    shutil.copy(os.path.join(looks, name + ".glsl"), os.path.join(out, blind + ".glsl"))
    if os.path.exists(os.path.join(looks, name + ".mask")):
        shutil.copy(os.path.join(looks, name + ".mask"), os.path.join(out, blind + ".mask"))
for name in KEEP:
    shutil.copy(os.path.join(looks, name + ".glsl"), os.path.join(out, name + ".glsl"))
open(os.path.join(out, ".hotkey"), "w").close()
print(len(key), "blind")

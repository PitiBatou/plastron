#!/usr/bin/env python3
"""The RG ARC-S's benchmarks, from the PC, over `ssh arcs` (see "Plan: benchmarking and rewind").

  bench.py install             build the tools in the build container, put them on the card
  bench.py refresh [SECONDS]   every lit output's real refresh rate
  bench.py gpu [LOOK ...]      what shader files cost the GPU; by default all on the card
  bench.py run LABEL           sample until a game ends, then add a row to out/bench.csv
  bench.py rewind [N] [EVERY]  rewind's cost per core, headless: N frames (1200), a state every EVERY (2)
  bench.py diatom [VAR=VALUE ...]  restart diatom at the shelf with its environment and these
                               (DIATOM_REWIND=0: rewind off); none, as launch.sh starts it
  bench.py parse LOGFILE       print the rows for every game in a tortos.log

For a run: start it at the shelf, launch the game (a fixed save state), play a fixed time,
leave it. Fast-forward's top speed, held in the game, is the headroom column."""
import csv
import os
import re
import shlex
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = "/mnt/SDCARD/.userdata/arcs/bench"
LOG = "/mnt/SDCARD/.userdata/arcs/logs/tortos.log"
LOOKS = "/mnt/SDCARD/.userdata/arcs/looks"
CSV = os.path.join(ROOT, "out", "bench.csv")
FIELDS = ["label", "core", "version", "game_w", "game_h", "mode", "filter", "rect", "frames", "secs", "fps",
          "target", "speed_pct", "ff_max_x", "frame_ms", "unshown_ms", "present_ms", "audio_dropped", "resyncs", "drift_mean_pct", "drift_limit_pct",
          "drift_last_pct", "queue_mean", "shown", "replaced", "repeated", "long_gaps", "draw_ms", "draw_max_ms",
          "cpu_avg", "cpu_max", "cpu_khz_avg", "cpu_c_max", "gpu_c_max", "gpu_mhz_max", "gpu_mhz_avg",
          "rss_mb_max", "mem_avail_mb_min", "batt_ma_avg", "batt_draw_ma", "batt_draw_secs", "batt_mv_min", "sample_secs",
          "rw_state_kb", "rw_save_ms", "rw_save_max_ms", "rw_change_kb", "rw_secs"]


def ssh(cmd, **kw):
    return subprocess.run(["ssh", "-o", "ConnectTimeout=20", "arcs", cmd], text=True, capture_output=True, **kw)


def games(lines):
    """Each game's summary, from its core's line to the screen's, the last the summary prints."""
    rows, g, before = [], None, []
    skip = ("dlopen ", "premapped ", "no usable state", "speed ", "display ", "warmup ", "option")
    for line in lines:
        if not line.startswith("diatom: "):
            continue
        s = line[8:].strip()
        m = re.match(r"(\d+)x(\d+) \(max \d+x\d+\) aspect [\d.]+, ([\d.]+) fps", s)
        if m and g is None:
            # A game starts here. Its core's name and version are the first line since the
            # last game's that isn't one of diatom's own.
            named = [b for b in before if not b.startswith(skip)]
            core, _, version = (named[0] if named else "").rpartition(" ")
            g = {"core": core, "version": version, "game_w": m[1], "game_h": m[2], "ff_max_x": 0}
            for b in before:
                d = re.match(r"display (\S+)\s+(\S+)\s+(\d+x\d+)", b)
                if d:
                    g.update(mode=d[1], filter=d[2], rect=d[3])
            before = []
            continue
        if g is None:
            before.append(s)
            continue
        m = re.match(r"display (\S+)\s+(\S+)\s+(\d+x\d+)", s)
        if m:
            g.update(mode=m[1], filter=m[2], rect=m[3])
        m = re.match(r"speed \d+x held [\d.]+s, reached ([\d.]+)x", s)
        if m:
            g["ff_max_x"] = max(g["ff_max_x"], float(m[1]))
        m = re.match(r"(\d+) frames in ([\d.]+)s = ([\d.]+) fps \(target ([\d.]+)\)", s)
        if m:
            g.update(frames=m[1], secs=m[2], fps=m[3], target=m[4])
            if float(m[4]):
                g["speed_pct"] = "%.2f" % (100 * float(m[3]) / float(m[4]))
        m = re.match(r"(\d+) more frames fast over .* = ([\d.]+)x", s)
        if m:
            g["ff_max_x"] = max(g["ff_max_x"], float(m[2]))
        m = re.search(r"a frame ([\d.]+) ms shown, ([\d.]+) ms unshown", s)
        if m:
            g.update(frame_ms=m[1], unshown_ms=m[2])
        # RikuGame: rewind's own summary (diatom src/rewind.c); "off" when the game's state is too big
        m = re.match(r"rewind state (\d+) KB every \d+ frames, save avg ([\d.]+) ms max ([\d.]+) ms, "
                     r"change avg ([\d.]+) KB, ring \d+ \((\d+) s\)", s)
        if m:
            g.update(rw_state_kb=m[1], rw_save_ms=m[2], rw_save_max_ms=m[3], rw_change_kb=m[4], rw_secs=m[5])
        m = re.match(r"rewind off, a state is (\d+) KB", s)
        if m:
            g.update(rw_state_kb=m[1], rw_save_ms="off")
        m = re.match(r"(\d+) resync", s)
        if m:
            g["resyncs"] = m[1]
        m = re.match(r"present avg ([\d.]+) ms", s)
        if m:
            g["present_ms"] = m[1]
        m = re.match(r"audio dropped (\d+)", s)
        if m:
            g["audio_dropped"] = m[1]
        m = re.match(r"rate control drift ([-+\d.]+)%", s)
        if m:
            g["drift_last_pct"] = m[1]
        m = re.match(r"rate control mean ([-+\d.]+)%, at its limit ([\d.]+)% of the time, queue mean (\d+)", s)
        if m:
            g.update(drift_mean_pct=m[1], drift_limit_pct=m[2], queue_mean=m[3])
        m = re.match(r"screen (\d+) frames shown, (\d+) replaced before showing, (\d+) refreshes repeated, "
                     r"(\d+) long gaps; draw avg ([\d.]+) ms max ([\d.]+) ms", s)
        if m:
            g.update(shown=m[1], replaced=m[2], repeated=m[3], long_gaps=m[4], draw_ms=m[5], draw_max_ms=m[6])
            rows.append(g)
            g = None
    return rows


def samples(path):
    with open(path, newline="", encoding="utf-8") as f:
        rows = [{k: float(v) for k, v in r.items()} for r in csv.DictReader(f) if all(r.values())]
    if not rows:
        return {}
    col = lambda k: [r[k] for r in rows]
    # Current is negative on battery, and the cable's charging is no measure of anything.
    # Over 300 mA of draw leaves out the seconds as the average still falls from a charge.
    draw = [r for r in rows if r["batt_ma"] < -300]
    avg = lambda k: sum(col(k)) / len(rows)
    return {"cpu_avg": "%.1f" % avg("cpu_pct"), "cpu_max": "%.0f" % max(col("cpu_pct")),
            "cpu_khz_avg": "%.0f" % avg("cpu_khz"), "cpu_c_max": "%.0f" % max(col("cpu_c")),
            "gpu_c_max": "%.0f" % max(col("gpu_c")), "gpu_mhz_max": "%.0f" % (max(col("gpu_hz")) / 1e6),
            "gpu_mhz_avg": "%.0f" % (avg("gpu_hz") / 1e6), "rss_mb_max": "%.1f" % (max(col("diatom_rss_kb")) / 1024),
            "mem_avail_mb_min": "%.0f" % (min(col("mem_avail_kb")) / 1024), "batt_ma_avg": "%.0f" % avg("batt_ma"),
            "batt_draw_ma": "%.0f" % (-sum(r["batt_ma"] for r in draw) / len(draw)) if draw else "",
            "batt_draw_secs": len(draw), "batt_mv_min": "%.0f" % min(r["batt_mv"] for r in draw) if draw else "",
            "sample_secs": len(rows)}


def add_row(row):
    new = not os.path.exists(CSV)
    os.makedirs(os.path.dirname(CSV), exist_ok=True)
    if not new:
        # A file from before a column was added: rewritten under today's header, old rows blank there
        with open(CSV, newline="", encoding="utf-8") as f:
            r = csv.DictReader(f)
            old = list(r) if r.fieldnames != FIELDS else None
        if old is not None:
            with open(CSV, "w", newline="", encoding="utf-8") as f:
                w = csv.DictWriter(f, FIELDS, extrasaction="ignore")
                w.writeheader()
                w.writerows(old)
    with open(CSV, "a", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, FIELDS, extrasaction="ignore")
        if new:
            w.writeheader()
        w.writerow(row)


def run(label):
    # By the count of finished games, so a game already running when this starts still counts
    finished = len(games(ssh("cat %s" % LOG).stdout.splitlines()))
    sample = "/tmp/bench-%d.csv" % int(time.time())
    ssh("sh %s/sampler.sh %s > /dev/null 2>&1 < /dev/null & " % (DIR, sample))
    print("sampling; launch the game, play, then leave it. Ctrl-C gives up.")
    try:
        while True:
            time.sleep(3)
            done = games(ssh("cat %s" % LOG).stdout.splitlines())
            if len(done) > finished:
                break
    finally:
        ssh("touch /tmp/bench-stop")
    time.sleep(1.5)
    local = os.path.join(ROOT, "out", "bench-samples-%s.csv" % re.sub(r"[^A-Za-z0-9_-]+", "_", label))
    os.makedirs(os.path.dirname(local), exist_ok=True)
    with open(local, "w", encoding="utf-8") as f:
        f.write(ssh("cat %s" % sample).stdout)
    row = {"label": label, **done[-1], **samples(local)}
    add_row(row)
    for k in FIELDS:
        print("%-18s %s" % (k, row.get(k, "")))


def install():
    tools = os.path.join(ROOT, "scripts", "bench")
    gcc = "/work/output-arcs/host/bin/aarch64-buildroot-linux-gnu-gcc"
    out = os.path.join(ROOT, "out", "bench")
    os.makedirs(out, exist_ok=True)
    build = ("%s -O2 -Wall -I/work/output-arcs/host/aarch64-buildroot-linux-gnu/sysroot/usr/include/libdrm "
             "-o /out/refresh /t/refresh.c -ldrm -lm && %s -O2 -Wall -o /out/gpubench /t/gpubench.c -lEGL -lGLESv2 "
             "&& chown %d:%d /out/refresh /out/gpubench") % (gcc, gcc, os.getuid(), os.getgid())
    subprocess.run(["docker", "run", "--rm", "--user", "root", "-v", "plastron-work:/work:ro", "-v", tools + ":/t:ro",
                    "-v", out + ":/out", "plastron-builder", "sh", "-c", build], check=True)
    ssh("mkdir -p %s" % DIR, check=True)
    for path, name in ((os.path.join(out, "refresh"), "refresh"), (os.path.join(out, "gpubench"), "gpubench"),
                       (os.path.join(tools, "sampler.sh"), "sampler.sh")):
        with open(path, "rb") as f:
            subprocess.run(["ssh", "arcs", "cat > %s/%s.new && chmod +x %s/%s.new && mv -f %s/%s.new %s/%s; sync"
                            % (DIR, name, DIR, name, DIR, name, DIR, name)], stdin=f, check=True)
    print("installed in", DIR)


REWIND_RUN = r'''
B=%s/rewindbench
mkdir -p /tmp/rewindbench /tmp/rwb-rom
grep "^sys|" /mnt/SDCARD/TortOS/systems.cfg | while IFS="|" read -r k name folder core tag card accent exts; do
  f=$(ls "/mnt/SDCARD/Roms/$folder" 2>/dev/null | grep -v "^map.txt$" | head -1)
  [ -n "$f" ] || { echo "$tag: no game"; continue; }
  rm -rf /tmp/rwb-rom/*
  g="/mnt/SDCARD/Roms/$folder/$f"
  case "$f" in *.zip) [ "$tag" = ARC ] || { unzip -q -o "$g" -d /tmp/rwb-rom && g=$(ls -d /tmp/rwb-rom/* | head -1); };; esac
  printf "%%s | " "$tag"
  timeout 180 $B "/mnt/SDCARD/TortOS/cores/${core}_libretro.so" "$g" /mnt/SDCARD/Bios %d %d 2>&1 | tail -1
done
rm -rf /tmp/rwb-rom
'''


def rewind(frames, every):
    """RikuGame: rewind's cost per core, headless, the first game of each shelf
    (rewindbench.c, with diatom's codec from ~/Developer/diatom)."""
    gcc = "/work/output-arcs/host/bin/aarch64-buildroot-linux-gnu-gcc"
    out = os.path.join(ROOT, "out", "bench")
    diatom = os.path.expanduser("~/Developer/diatom")
    os.makedirs(out, exist_ok=True)
    build = ("%s -O2 -Wall -Wextra -Wno-unused-parameter -I/d/src -I/d/include -o /out/rewindbench "
             "/t/rewindbench.c /d/src/rewind.c -ldl && chown %d:%d /out/rewindbench") % (gcc, os.getuid(), os.getgid())
    subprocess.run(["docker", "run", "--rm", "--user", "root", "-v", "plastron-work:/work:ro",
                    "-v", os.path.join(ROOT, "scripts", "bench") + ":/t:ro", "-v", diatom + ":/d:ro",
                    "-v", out + ":/out", "plastron-builder", "sh", "-c", build], check=True)
    ssh("mkdir -p %s" % DIR, check=True)
    with open(os.path.join(out, "rewindbench"), "rb") as f:
        subprocess.run(["ssh", "arcs", "cat > %s/rewindbench.new && chmod +x %s/rewindbench.new && "
                        "mv -f %s/rewindbench.new %s/rewindbench" % (DIR, DIR, DIR, DIR)], stdin=f, check=True)
    print(ssh("sh -s", input=REWIND_RUN % (DIR, frames, every)).stdout, end="")


# Restarts the resident with launch.sh's environment (read from the running one) and the extras.
# Only at the shelf: a game in play would lose its unsaved progress.
DIATOM_RESTART = r'''
set -e
pid=$(cat /tmp/diatom.pid)
[ "$(cat /proc/$pid/comm)" = diatom ]
# launch.sh's values are paths and words: no quotes in them, checked
tr "\0" "\n" < /proc/$pid/environ | grep -v "^DIATOM_REWIND" > /tmp/diatom.env
! grep -q "'" /tmp/diatom.env
env=$(sed "s/=/='/; s/$/'/" /tmp/diatom.env | tr "\n" " ")
kill $pid; sleep 1
rm -f /tmp/diatom.sock
cd /mnt/SDCARD/TortOS
eval "env -i $env %s /mnt/SDCARD/TortOS/diatom --socket /tmp/diatom.sock --cores /mnt/SDCARD/TortOS/cores \
  --save /mnt/SDCARD/Saves --system /mnt/SDCARD/Bios >> /mnt/SDCARD/.userdata/arcs/logs/tortos.log 2>&1 < /dev/null &"
echo $! > /tmp/diatom.pid
sleep 1
tr "\0" "\n" < /proc/$(cat /tmp/diatom.pid)/environ | grep "^DIATOM_" || echo "no DIATOM_ settings"
'''


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "install":
        install()
    elif cmd == "refresh":
        print(ssh("%s/refresh %s" % (DIR, shlex.quote(sys.argv[2]) if len(sys.argv) > 2 else "")).stdout, end="")
    elif cmd == "gpu":
        looks = " ".join(shlex.quote(a) for a in sys.argv[2:]) or "*.glsl"
        r = ssh("cd %s && %s/gpubench %s" % (LOOKS, DIR, looks))
        print(r.stdout, end="")
    elif cmd == "rewind":
        rewind(int(sys.argv[2]) if len(sys.argv) > 2 else 1200, int(sys.argv[3]) if len(sys.argv) > 3 else 2)
    elif cmd == "diatom":
        extra = sys.argv[2:]
        if not all(re.fullmatch(r"DIATOM_[A-Z_]+=[A-Za-z0-9_.]*", a) for a in extra):
            sys.exit("only DIATOM_NAME=value")
        r = ssh("sh -s", input=DIATOM_RESTART % " ".join(extra))
        print(r.stdout + r.stderr, end="")
    elif cmd == "run" and len(sys.argv) == 3:
        run(sys.argv[2])
    elif cmd == "parse" and len(sys.argv) == 3:
        with open(sys.argv[2], encoding="utf-8", errors="replace") as f:
            for g in games(f):
                print(g)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

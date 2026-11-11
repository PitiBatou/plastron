#!/bin/sh
# Checks the ARC-S Bluetooth script's daemon tracking
# (board/arcs/rootfs-overlay/etc/init.d/bluetooth: started, running, daemon,
# stopd) on the host, with real processes and a folder for /var/run: a PID
# reused by another process is never taken for the daemon or signalled, a
# stale file is removed, a daemon that ignores TERM is reported and kept
# track of. No device, no root.
set -u
B=$(dirname "$0")/../buildroot/board/arcs/rootfs-overlay/etc/init.d/bluetooth
T=$(mktemp -d)
fails=0
sed -n '/^started() {/,/^}/p;/^running() {/,/^}/p;/^daemon() {/,/^}/p;/^stopd() {/,/^}/p' "$B" |
	sed "s#/dev/kmsg#$T/kmsg#g" > "$T/fn.sh"
. "$T/fn.sh"
RUN=$T
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

daemon one sleep 30
p=$(cat $T/one.pid)
[ -n "$p" ] && [ "$(cat $T/one.start)" = "$(started $p)" ] && running one &&
	ok "a daemon started: PID and start time kept" || bad "a daemon started"
daemon one sleep 30
[ "$(cat $T/one.pid)" = "$p" ] && ok "started again: the running one kept, no second" ||
	bad "started again"
stopd one && [ ! -e $T/one.pid ] && [ ! -e $T/one.start ] && [ ! -d /proc/$p ] &&
	ok "stopped: gone, files removed" || bad "stopped"

# The PID now another process's (this shell's own), its start time not the daemon's
echo $$ > $T/two.pid
echo 1 > $T/two.start
! running two && ok "a reused PID isn't the daemon" || bad "a reused PID"
stopd two && [ ! -e $T/two.pid ] && kill -0 $$ &&
	ok "a reused PID: not signalled, stale files removed" || bad "a reused PID stopped"

# A PID file left by a daemon that died
sleep 30 & q=$!
echo $q > $T/three.pid
started $q > $T/three.start
kill $q; wait $q 2> /dev/null
! running three && ok "a dead daemon isn't running" || bad "a dead daemon"
stopd three && [ ! -e $T/three.pid ] && ok "a dead daemon: stale files removed" || bad "a dead daemon stopped"

# A daemon that exits at once: not running, as soon as it has
daemon four false
sleep 0.3
! running four && ok "a daemon that exits at once isn't running" || bad "exits at once"

# A daemon that ignores TERM
daemon five sh -c 'trap "" TERM; while :; do sleep 1; done'
r=$(cat $T/five.pid)
if stopd five; then bad "TERM ignored: stopd said stopped"
elif [ -e $T/five.pid ] && running five && grep -q "five didn't stop" $T/kmsg; then
	ok "TERM ignored: reported, still tracked"
else bad "TERM ignored"; fi
kill -9 $r 2> /dev/null; wait $r 2> /dev/null

# A name with spaces and brackets in /proc/PID/stat
cp "$(command -v sleep)" "$T/s) (x"
"$T/s) (x" 30 & q=$!
[ -n "$(started $q)" ] && [ "$(started $q)" = "$(sed 's/.*) //' /proc/$q/stat | cut -d' ' -f20)" ] &&
	ok "a name with \") \" in it: the start time found after it" || bad "a name with ) in it"
kill $q; wait $q 2> /dev/null

rm -rf "$T"
sh -n "$B" || bad "the script's syntax"
if [ $fails -ne 0 ]; then echo "$fails Bluetooth daemon check(s) failed"; exit 1; fi
echo "ok: the Bluetooth daemons' PID files"

#!/bin/sh
# One CSV line a second until /tmp/bench-stop appears, on the device: what the sampler
# in the benchmarking plan asks for. CPU % is the whole machine's, 4 cores = 100.
#   sampler.sh OUT.csv
OUT=$1
rm -f /tmp/bench-stop
echo "uptime,cpu_pct,cpu_khz,cpu_c,gpu_c,gpu_hz,mem_avail_kb,diatom_rss_kb,batt_ma,batt_mv,batt_pct" > "$OUT"
read -r _ u n s i w q sq st _ < /proc/stat
pt=$((u + n + s + i + w + q + sq + st)); pi=$((i + w))
Z=/sys/class/thermal
B=/sys/class/power_supply/battery
while [ ! -e /tmp/bench-stop ]; do
	sleep 1
	read -r _ u n s i w q sq st _ < /proc/stat
	t=$((u + n + s + i + w + q + sq + st)); id=$((i + w))
	dt=$((t - pt)); pct=0
	[ "$dt" -gt 0 ] && pct=$((100 * (dt - (id - pi)) / dt))
	pt=$t; pi=$id
	pid=$(pidof diatom | cut -d" " -f1); rss=0
	[ -n "$pid" ] && rss=$(sed -n "s/^VmRSS:[^0-9]*\([0-9]*\).*/\1/p" /proc/"$pid"/status)
	avail=$(sed -n "s/^MemAvailable:[^0-9]*\([0-9]*\).*/\1/p" /proc/meminfo)
	read -r up _ < /proc/uptime
	echo "$up,$pct,$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq),$(($(cat $Z/thermal_zone0/temp) / 1000)),$(($(cat $Z/thermal_zone1/temp) / 1000)),$(cat /sys/class/devfreq/fde60000.gpu/cur_freq),$avail,${rss:-0},$(($(cat $B/current_avg) / 1000)),$(($(cat $B/voltage_avg) / 1000)),$(cat $B/capacity)" >> "$OUT"
done

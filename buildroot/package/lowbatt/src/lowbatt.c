/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * lowbatt: the red light warns of a low battery (the RG ARC-S's red:status).
 *
 * On the battery, at 10% or under, it flashes once every five seconds. The
 * level is the kernel's estimate, from the RK817's charge counter; in case
 * that is off, a battery voltage under 3.5 V counts as low too, whatever the
 * level says (the battery's empty is 3.4 V). Plugged in, the light stays
 * off: the amber one shows charging. Otherwise it looks every half minute.
 * Started by init, with respawn.
 */
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define BATTERY "/sys/class/power_supply/battery/"
#define CHARGER "/sys/class/power_supply/charger/online"
#define LED     "/sys/class/leds/red:status/brightness"

#define LOW_PERCENT 10
#define FLOOR_UV    3500000

/* -1 if it can't be read */
static int read_int(const char *path)
{
	FILE *f = fopen(path, "r");
	int value;

	if (!f)
		return -1;
	if (fscanf(f, "%d", &value) != 1)
		value = -1;
	fclose(f);
	return value;
}

static void light(int on)
{
	FILE *f = fopen(LED, "w");

	if (f) {
		fputs(on ? "255" : "0", f);
		fclose(f);
	}
}

static void log_to_kernel(const char *text)
{
	FILE *f = fopen("/dev/kmsg", "w");

	if (f) {
		fputs(text, f);
		fclose(f);
	}
}

int main(void)
{
	if (access(LED, W_OK) != 0 || read_int(BATTERY "capacity") < 0) {
		log_to_kernel("lowbatt: no battery or no red light\n");
		/* init respawns us; don't spin */
		sleep(10);
		return 1;
	}

	light(0);
	for (;;) {
		int percent = read_int(BATTERY "capacity");
		int uv = read_int(BATTERY "voltage_avg");
		int low = read_int(CHARGER) != 1 &&
			((percent >= 0 && percent <= LOW_PERCENT) ||
			 (uv > 0 && uv < FLOOR_UV));

		if (low) {
			light(1);
			usleep(200000);
			light(0);
			sleep(5);
		} else {
			sleep(30);
		}
	}
}

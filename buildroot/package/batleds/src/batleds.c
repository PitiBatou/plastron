/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * batleds: the RG ARC-S's three lights show the battery.
 *
 * They share one window, so one shows at a time:
 *
 *   - Charging: amber.
 *   - On the battery and low: red, flashing once every five seconds. Low is
 *     10% or under by the kernel's estimate or, in case the RK817's charge
 *     counter is off, under 3.35 V whatever the estimate says (the battery's
 *     empty is 3.4 V at rest, and it is read under load, lower: see
 *     FLOOR_UV).
 *   - Otherwise (on the battery, or plugged in and full): green.
 *
 * It looks every five seconds. Not the kernel's LED triggers: the RK817
 * driver tells them of plugging in before it has read the new status, and
 * of nothing it finds on its own 8-second poll, so the charging light
 * missed changes. Started by init, with respawn.
 */
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define BATTERY "/sys/class/power_supply/battery/"
#define CHARGER "/sys/class/power_supply/charger/online"
#define LEDS    "/sys/class/leds/"

#define LOW_PERCENT 10
/* The floor only catches a charge counter gone wrong, below where 10% falls:
 * logged 2026-10-31 over a 4.6 h discharge at about 590 mA, the RK817's
 * voltage_avg read 3.51 V at 22% already (it reads the battery under load),
 * and the device tree's table puts 10% at about 3.42 V under that load and
 * 5% at 3.38 V. 3.35 V is some 2-3% left. At 3.5 V the light came on at
 * about 20% */
#define FLOOR_UV    3350000

enum { GREEN, AMBER, RED, NLEDS };
static const char *const names[NLEDS] = {
	"green:power", "amber:charging", "red:status"
};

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

static int write_led(int led, const char *file, const char *value)
{
	char path[64];
	FILE *f;

	snprintf(path, sizeof(path), LEDS "%s/%s", names[led], file);
	if (!(f = fopen(path, "w")))
		return -1;
	fputs(value, f);
	return fclose(f);
}

/* One light on, or none */
static void show(int on)
{
	for (int led = 0; led < NLEDS; led++)
		write_led(led, "brightness", led == on ? "255" : "0");
}

static int charging(void)
{
	FILE *f = fopen(BATTERY "status", "r");
	char status[32] = "";

	if (f) {
		if (!fgets(status, sizeof(status), f))
			status[0] = '\0';
		fclose(f);
	}
	return strncmp(status, "Charging", 8) == 0;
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
	int shown = -2;

	/* The lights are ours alone: no kernel trigger moves them */
	for (int led = 0; led < NLEDS; led++) {
		if (write_led(led, "trigger", "none") != 0 ||
		    read_int(BATTERY "capacity") < 0) {
			log_to_kernel("batleds: no battery or no lights\n");
			/* init respawns us; don't spin */
			sleep(10);
			return 1;
		}
	}

	for (;;) {
		int percent = read_int(BATTERY "capacity");
		int uv = read_int(BATTERY "voltage_avg");
		int low = read_int(CHARGER) != 1 &&
			((percent >= 0 && percent <= LOW_PERCENT) ||
			 (uv > 0 && uv < FLOOR_UV));

		if (charging()) {
			if (shown != AMBER)
				show(shown = AMBER);
		} else if (low) {
			show(RED);
			usleep(200000);
			show(shown = -1);
		} else if (shown != GREEN) {
			show(shown = GREEN);
		}
		sleep(5);
	}
}

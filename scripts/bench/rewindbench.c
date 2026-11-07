/* RikuGame: what rewind would cost a core, measured with no screen.
 *
 * A bare libretro frontend: loads a core and a game, plays FRAMES frames with
 * no input, video or sound (warming up first), and saves the state every
 * EVERY frames as rewind does, with diatom's own codec (diatom src/rewind.c,
 * linked in). Prints one line: the core frame's cost, a state's size, saving
 * it, coding the change, the change's size, and how many seconds a 32 MB ring
 * would hold. Runs beside TortOS at the shelf: it uses one core of four.
 *
 *   rewindbench <core.so> <game> <system dir> [frames] [every]
 *
 * Built by bench.py with the device's toolchain. The game's frames are its
 * first ones, an attract mode or a title screen, which change less than play
 * does: read the sizes as a floor. */
#include <dlfcn.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "libretro.h"
#include "rewind.h"

/* diatom's codec needs these two; nothing else of it is linked */
uint64_t diatom_port_now_us(void)
{
	struct timespec t;

	clock_gettime(CLOCK_MONOTONIC, &t);
	return (uint64_t)t.tv_sec * 1000000u + (uint64_t)t.tv_nsec / 1000u;
}
void diatom_cheevos_runtime_reset(void) {}

static const char *g_sysdir;
static const char *g_savedir = "/tmp/rewindbench";

static void log_cb(enum retro_log_level l, const char *fmt, ...) { (void)l; (void)fmt; }

static bool env_cb(unsigned cmd, void *data)
{
	switch (cmd & 0xffff) {
	case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY: *(const char **)data = g_sysdir; return true;
	case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:   *(const char **)data = g_savedir; return true;
	case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT:     return true;
	case RETRO_ENVIRONMENT_GET_CAN_DUPE:         *(bool *)data = true; return true;
	case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
		((struct retro_log_callback *)data)->log = log_cb;
		return true;
	case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:  *(bool *)data = false; return true;
	default: return false;
	}
}
static void video_cb(const void *d, unsigned w, unsigned h, size_t p) { (void)d; (void)w; (void)h; (void)p; }
static void audio_cb(int16_t l, int16_t r) { (void)l; (void)r; }
static size_t audio_batch_cb(const int16_t *d, size_t f) { (void)d; return f; }
static void poll_cb(void) {}
static int16_t input_cb(unsigned p, unsigned d, unsigned i, unsigned id) { (void)p; (void)d; (void)i; (void)id; return 0; }

#define SYM(name) do { if (!(*(void **)&name = dlsym(h, #name))) { \
	fprintf(stderr, "no %s\n", #name); return 1; } } while (0)

static void *read_all(const char *path, size_t *n)
{
	FILE *f = fopen(path, "rb");
	void *buf;
	long sz;

	if (!f) return NULL;
	fseek(f, 0, SEEK_END);
	sz = ftell(f);
	fseek(f, 0, SEEK_SET);
	buf = malloc((size_t)sz);
	if (buf && fread(buf, 1, (size_t)sz, f) != (size_t)sz) { free(buf); buf = NULL; }
	fclose(f);
	*n = (size_t)sz;
	return buf;
}

int main(int argc, char **argv)
{
	void (*retro_set_environment)(retro_environment_t);
	void (*retro_set_video_refresh)(retro_video_refresh_t);
	void (*retro_set_audio_sample)(retro_audio_sample_t);
	void (*retro_set_audio_sample_batch)(retro_audio_sample_batch_t);
	void (*retro_set_input_poll)(retro_input_poll_t);
	void (*retro_set_input_state)(retro_input_state_t);
	void (*retro_init)(void);
	void (*retro_get_system_info)(struct retro_system_info *);
	bool (*retro_load_game)(const struct retro_game_info *);
	void (*retro_run)(void);
	size_t (*retro_serialize_size)(void);
	bool (*retro_serialize)(void *, size_t);
	struct retro_system_info si;
	struct retro_game_info gi = { 0 };
	int frames = argc > 4 ? atoi(argv[4]) : 1200, every = argc > 5 ? atoi(argv[5]) : 2;
	uint64_t run_us = 0, save_us = 0, enc_us = 0, save_max = 0, enc_max = 0, bytes = 0;
	size_t n = 0, len;
	uint8_t *prev = NULL, *next = NULL, *enc = NULL;
	int i, saves = 0;
	void *h;

	if (argc < 4) { fprintf(stderr, "rewindbench <core.so> <game> <system dir> [frames] [every]\n"); return 2; }
	g_sysdir = argv[3];
	if (!(h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL))) { fprintf(stderr, "%s\n", dlerror()); return 1; }
	SYM(retro_set_environment); SYM(retro_set_video_refresh); SYM(retro_set_audio_sample);
	SYM(retro_set_audio_sample_batch); SYM(retro_set_input_poll); SYM(retro_set_input_state);
	SYM(retro_init); SYM(retro_get_system_info); SYM(retro_load_game); SYM(retro_run);
	SYM(retro_serialize_size); SYM(retro_serialize);

	retro_set_environment(env_cb);
	retro_init();
	retro_set_video_refresh(video_cb);
	retro_set_audio_sample(audio_cb);
	retro_set_audio_sample_batch(audio_batch_cb);
	retro_set_input_poll(poll_cb);
	retro_set_input_state(input_cb);
	retro_get_system_info(&si);
	gi.path = argv[2];
	if (!si.need_fullpath && !(gi.data = read_all(argv[2], &gi.size))) {
		fprintf(stderr, "can't read %s\n", argv[2]);
		return 1;
	}
	if (!retro_load_game(&gi)) { fprintf(stderr, "%s refused the game\n", si.library_name); return 1; }

	for (i = 0; i < 300; i++) retro_run();          /* past the first frames */
	for (i = 0; i < frames; i++) {
		uint64_t a = diatom_port_now_us(), b, c;

		retro_run();
		run_us += diatom_port_now_us() - a;
		if ((i + 1) % every) continue;

		a = diatom_port_now_us();
		if (retro_serialize_size() != n) {
			n = retro_serialize_size();
			/* Three copies of a state are held here. Espgaluda II's is 140
			 * MB: with TortOS fetching art beside it, the device ran out of
			 * memory and rebooted (2026-11-07). diatom never rewinds past 2
			 * MB; 32 MB is plenty to measure. */
			if (n > 32u << 20) {
				printf("%s %s | state %zu KB: too big to measure here, rewind is off for it\n",
				       si.library_name, si.library_version, n / 1024);
				return 0;
			}
			free(prev); free(next); free(enc);
			prev = malloc(n); next = malloc(n); enc = malloc(n + n / 64 + 16);
			saves = 0;
		}
		if (!retro_serialize(next, n)) { fprintf(stderr, "serialize failed\n"); return 1; }
		b = diatom_port_now_us();
		if (saves) {
			len = diatom_rewind_encode(prev, next, n, enc);
			c = diatom_port_now_us();
			bytes += len;
			enc_us += c - b;
			if (c - b > enc_max) enc_max = c - b;
		}
		save_us += b - a;
		if (b - a > save_max) save_max = b - a;
		{ uint8_t *t = prev; prev = next; next = t; }
		saves++;
	}
	if (saves < 2) { fprintf(stderr, "too few saves\n"); return 1; }
	{
		double chg = (double)bytes / (saves - 1);
		double ring_s = (32.0 * 1048576.0) / chg * every / 60.0;

		printf("%s %s | frame %.2f ms | state %zu KB | save %.2f ms (max %.2f) | "
		       "code %.2f ms (max %.2f) | change %.1f KB | 32 MB holds %.0f s\n",
		       si.library_name, si.library_version, run_us / 1000.0 / frames, n / 1024,
		       save_us / 1000.0 / saves, save_max / 1000.0,
		       enc_us / 1000.0 / (saves - 1), enc_max / 1000.0, chg / 1024.0, ring_s);
	}
	return 0;
}

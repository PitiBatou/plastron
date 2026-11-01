/* Parses a device's ALSA configuration with alsa-lib, the way alsa-lib reads
 * it on the device, so a file it would reject never ships: the target's
 * alsa.conf first, then each further file merged into the same tree, as
 * alsa.conf's load hook merges /etc/asound.conf. A file that does not parse,
 * or clashes with what alsa.conf defines, fails here; on the device it makes
 * alsa-lib drop the whole configuration, and every program loses its sound
 * (the RG ARC-S's pcm.hdmi, 2026-11-01, clashing with alsa.conf's own hdmi
 * alias). Then each PCM named with -p must be defined as a compound with a
 * type, so a name that only resolves to alsa-lib's own alias is caught too.
 *
 *   alsa-conf-check ALSA.CONF [-p PCM]... FILE...
 *
 * Built and run by board/arcs/post-build.sh with the build host's alsa-lib;
 * the parser is the same, whatever the version on the device. */
#include <alsa/asoundlib.h>
#include <stdio.h>
#include <string.h>

static int load(snd_config_t *top, const char *path)
{
	snd_input_t *in;
	int err = snd_input_stdio_open(&in, path, "r");

	if (err < 0) {
		fprintf(stderr, "alsa-conf-check: %s: %s\n", path, snd_strerror(err));
		return -1;
	}
	err = snd_config_load(top, in);
	snd_input_close(in);
	if (err < 0) {
		fprintf(stderr, "alsa-conf-check: %s does not load: %s\n", path, snd_strerror(err));
		return -1;
	}
	return 0;
}

int main(int argc, char **argv)
{
	snd_config_t *top, *pcm, *type;
	const char *pcms[32];
	int i, npcm = 0, nfile = 0, bad = 0;

	if (argc < 3) {
		fprintf(stderr, "usage: alsa-conf-check ALSA.CONF [-p PCM]... FILE...\n");
		return 2;
	}
	if (snd_config_top(&top) < 0 || load(top, argv[1]) < 0) return 1;
	for (i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "-p") && i + 1 < argc) {
			if (npcm < 32) pcms[npcm++] = argv[++i];
			continue;
		}
		if (load(top, argv[i]) < 0) return 1;
		nfile++;
	}
	for (i = 0; i < npcm; i++) {
		char key[96];

		snprintf(key, sizeof key, "pcm.%s", pcms[i]);
		if (snd_config_search(top, key, &pcm) < 0 ||
		    snd_config_get_type(pcm) != SND_CONFIG_TYPE_COMPOUND ||
		    snd_config_search(pcm, "type", &type) < 0) {
			fprintf(stderr, "alsa-conf-check: %s is not defined as a PCM of its own\n", key);
			bad = 1;
		}
	}
	snd_config_delete(top);
	if (!bad) printf("alsa-conf-check: %d file(s) load, %d PCM(s) defined\n", nfile, npcm);
	return bad;
}

/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * jackswitch: sound follows the headphone jack.
 *
 * The kernel sees headphones go in and out (the RK817's "Headphones" input
 * device reports SW_HEADPHONE_INSERT), but nothing in it moves the sound:
 * the codec's "Playback Mux" stays on whatever it was set to. This sets it
 * to HP while headphones are in and SPK otherwise, once at startup and then
 * on every change. It sleeps in read() in between.
 *
 * RikuGame: on the RG ARC-S the speaker's amplifier is fed from the headphone outputs,
 * so the mux stays on HP for both, and the device tree's "Internal Speakers"
 * pin switch turns the speaker off while headphones are in. Which of the two
 * a device does is told by whether its card has that switch. The card is the
 * one with a "Playback Mux": on the ARC-S that's card 1, as HDMI is card 0.
 */
#include <alsa/asoundlib.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define BIT_IS_SET(array, bit) ((array)[(bit) / 8] & (1 << ((bit) % 8)))

static int open_headphone_jack(void)
{
	for (int i = 0; i < 32; i++) {
		char path[32];
		unsigned char switches[SW_MAX / 8 + 1] = { 0 };

		snprintf(path, sizeof(path), "/dev/input/event%d", i);
		int fd = open(path, O_RDONLY | O_CLOEXEC);
		if (fd < 0)
			continue;
		if (ioctl(fd, EVIOCGBIT(EV_SW, sizeof(switches)), switches) >= 0 &&
		    BIT_IS_SET(switches, SW_HEADPHONE_INSERT))
			return fd;
		close(fd);
	}
	return -1;
}

static int headphones_in(int fd)
{
	unsigned char switches[SW_MAX / 8 + 1] = { 0 };

	if (ioctl(fd, EVIOCGSW(sizeof(switches)), switches) < 0)
		return 0;
	return BIT_IS_SET(switches, SW_HEADPHONE_INSERT) != 0;
}

static void log_to_kernel(const char *text)
{
	int fd = open("/dev/kmsg", O_WRONLY | O_CLOEXEC);

	if (fd >= 0) {
		write(fd, text, strlen(text));
		close(fd);
	}
}

/* RikuGame: the first sound card with a "Playback Mux" control, or NULL */
static snd_ctl_t *open_codec(void)
{
	int card = -1;

	while (snd_card_next(&card) == 0 && card >= 0) {
		char name[16];
		snd_ctl_t *ctl;
		snd_ctl_elem_id_t *id;
		snd_ctl_elem_info_t *info;

		snprintf(name, sizeof(name), "hw:%d", card);
		if (snd_ctl_open(&ctl, name, 0) < 0)
			continue;
		snd_ctl_elem_id_alloca(&id);
		snd_ctl_elem_info_alloca(&info);
		snd_ctl_elem_id_set_interface(id, SND_CTL_ELEM_IFACE_MIXER);
		snd_ctl_elem_id_set_name(id, "Playback Mux");
		snd_ctl_elem_info_set_id(info, id);
		if (snd_ctl_elem_info(ctl, info) == 0)
			return ctl;
		snd_ctl_close(ctl);
	}
	return NULL;
}

/* Sets the "Internal Speakers Switch"; -1 if the card has none */
static int set_speaker(snd_ctl_t *ctl, int on)
{
	snd_ctl_elem_id_t *id;
	snd_ctl_elem_value_t *value;

	snd_ctl_elem_id_alloca(&id);
	snd_ctl_elem_value_alloca(&value);

	snd_ctl_elem_id_set_interface(id, SND_CTL_ELEM_IFACE_MIXER);
	snd_ctl_elem_id_set_name(id, "Internal Speakers Switch");
	snd_ctl_elem_value_set_id(value, id);
	snd_ctl_elem_value_set_boolean(value, 0, on);
	return snd_ctl_elem_write(ctl, value) < 0 ? -1 : 0;
}

/* Picks the mux item by name, so it doesn't depend on the order */
static int set_output(snd_ctl_t *ctl, const char *output)
{
	snd_ctl_elem_id_t *id;
	snd_ctl_elem_info_t *info;
	snd_ctl_elem_value_t *value;

	snd_ctl_elem_id_alloca(&id);
	snd_ctl_elem_info_alloca(&info);
	snd_ctl_elem_value_alloca(&value);

	snd_ctl_elem_id_set_interface(id, SND_CTL_ELEM_IFACE_MIXER);
	snd_ctl_elem_id_set_name(id, "Playback Mux");
	snd_ctl_elem_info_set_id(info, id);
	if (snd_ctl_elem_info(ctl, info) < 0)
		return -1;

	unsigned int items = snd_ctl_elem_info_get_items(info);
	for (unsigned int item = 0; item < items; item++) {
		snd_ctl_elem_info_set_item(info, item);
		if (snd_ctl_elem_info(ctl, info) < 0)
			return -1;
		if (strcmp(snd_ctl_elem_info_get_item_name(info), output))
			continue;
		snd_ctl_elem_value_set_id(value, id);
		snd_ctl_elem_value_set_enumerated(value, 0, item);
		return snd_ctl_elem_write(ctl, value) < 0 ? -1 : 0;
	}
	return -1;
}

/* RikuGame: sound to the headphones or the speaker, whichever way this card does it */
static int follow_jack(snd_ctl_t *ctl, int headphones, int speaker_switch)
{
	if (speaker_switch)
		return set_speaker(ctl, !headphones);
	return set_output(ctl, headphones ? "HP" : "SPK");
}

int main(void)
{
	int fd = open_headphone_jack();
	snd_ctl_t *ctl = fd < 0 ? NULL : open_codec();

	if (!ctl) {
		log_to_kernel("jackswitch: no headphone jack or no sound card\n");
		/* init respawns us; don't spin */
		sleep(10);
		return 1;
	}

	/* RikuGame: A card with the speaker switch keeps the mux on HP throughout */
	int speaker_switch = set_speaker(ctl, !headphones_in(fd)) == 0;
	if ((speaker_switch && set_output(ctl, "HP") < 0) ||
	    (!speaker_switch && set_output(ctl, headphones_in(fd) ? "HP" : "SPK") < 0)) {
		log_to_kernel("jackswitch: can't set Playback Mux\n");
		sleep(10);
		return 1;
	}

	struct input_event event;
	while (read(fd, &event, sizeof(event)) == sizeof(event)) {
		if (event.type == EV_SW && event.code == SW_HEADPHONE_INSERT)
			follow_jack(ctl, event.value, speaker_switch);   /* RikuGame */
	}
	return 1;
}

/* A screen's real refresh rate, from the kernel's own vblank timestamps. Asks only
 * for vblank waits, so it runs beside TortOS and diatom without taking the display.
 *
 *   refresh [seconds]        every lit output, one after the other
 *
 * The rate is a straight-line fit of timestamp against vblank number, so it reads
 * far finer than any one interval. Stated beside it, the rate the mode claims: pixel
 * clock / (htotal x vtotal). Output: name, mode, claimed Hz, measured Hz, frames,
 * interval's standard deviation in us, vblanks missed by this tool. */
#include <fcntl.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

static const char *output_of(int fd, drmModeRes *r, uint32_t crtc)
{
	static char name[32];
	int i;

	snprintf(name, sizeof name, "crtc%u", crtc);
	for (i = 0; i < r->count_connectors; i++) {
		drmModeConnector *c = drmModeGetConnector(fd, r->connectors[i]);
		drmModeEncoder *e = c && c->encoder_id ? drmModeGetEncoder(fd, c->encoder_id) : NULL;

		if (e && e->crtc_id == crtc)
			snprintf(name, sizeof name, "%s", drmModeGetConnectorTypeName(c->connector_type));
		if (e) drmModeFreeEncoder(e);
		if (c) drmModeFreeConnector(c);
	}
	return name;
}

static void measure(int fd, const char *name, int pipe, const drmModeModeInfo *m, double seconds)
{
	double claimed = m->clock * 1000.0 / ((double)m->htotal * m->vtotal);
	int n = (int)(seconds * (claimed > 1 ? claimed : 60)), i, got = 0;
	double sx = 0, sy = 0, sxx = 0, sxy = 0, prev = 0, si = 0, sii = 0;
	unsigned first = 0, last = 0;

	if (n < 30) n = 30;
	for (i = 0; i < n; i++) {
		drmVBlank v;
		double t, x;

		memset(&v, 0, sizeof v);
		v.request.type = DRM_VBLANK_RELATIVE;
		if (pipe == 1) v.request.type |= DRM_VBLANK_SECONDARY;
		else if (pipe > 1) v.request.type |= (unsigned)pipe << DRM_VBLANK_HIGH_CRTC_SHIFT;
		v.request.sequence = 1;
		if (drmWaitVBlank(fd, &v)) {
			perror("drmWaitVBlank");
			return;
		}
		t = v.reply.tval_sec + v.reply.tval_usec / 1e6;
		if (!got) first = v.reply.sequence;
		last = v.reply.sequence;
		x = (double)(unsigned)(v.reply.sequence - first);
		sx += x; sy += t; sxx += x * x; sxy += x * t;
		if (got) {
			si += t - prev;
			sii += (t - prev) * (t - prev);
		}
		prev = t;
		got++;
	}
	{
		double d = got * sxx - sx * sx;
		double period = d != 0 ? (got * sxy - sx * sy) / d : 0;
		double mean = si / (got - 1);
		double var = sii / (got - 1) - mean * mean;

		printf("%-8s %dx%d claimed %.4f Hz measured %.4f Hz over %d frames, %.1f s; "
		       "sd %.0f us; missed %d\n",
		       name, m->hdisplay, m->vdisplay, claimed, period > 0 ? 1.0 / period : 0, got,
		       si, var > 0 ? sqrt(var) * 1e6 : 0, (int)(last - first + 1) - got);
	}
}

int main(int argc, char **argv)
{
	double seconds = argc > 1 ? atof(argv[1]) : 20;
	int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC), i, lit = 0;
	drmModeRes *r;

	if (fd < 0 || !(r = drmModeGetResources(fd))) {
		perror("/dev/dri/card0");
		return 1;
	}
	for (i = 0; i < r->count_crtcs; i++) {
		drmModeCrtc *c = drmModeGetCrtc(fd, r->crtcs[i]);

		if (c && c->mode_valid && c->buffer_id) {
			measure(fd, output_of(fd, r, c->crtc_id), i, &c->mode, seconds);
			lit++;
		}
		if (c) drmModeFreeCrtc(c);
	}
	if (!lit) puts("no output is lit");
	return 0;
}

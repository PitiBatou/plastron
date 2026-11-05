/* What a shader file costs the GPU, away from any game: ms a frame at the panel's
 * 640x480, 720p's 960x720 and 1080p's 1440x1080, into an FBO, a 256x224 frame uploaded
 * as diatom does, then glFinish. Prints mean(best) per size. Best-case figures: the GPU
 * has ramped up and nothing else is drawing.
 *
 *   gpubench look.glsl ... */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static char *read_file(const char *p)
{
	FILE *f = fopen(p, "rb");
	long n;
	char *b;

	if (!f) return NULL;
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	rewind(f);
	b = malloc((size_t)n + 1);
	if (fread(b, 1, (size_t)n, f) != (size_t)n) n = 0;
	b[n] = 0;
	fclose(f);
	return b;
}

static GLuint stage(GLenum t, const char *ver, const char *head, const char *text, int quiet)
{
	const char *s[3] = { ver, head, text };
	GLuint o = glCreateShader(t);
	GLint ok;

	glShaderSource(o, 3, s, NULL);
	glCompileShader(o);
	glGetShaderiv(o, GL_COMPILE_STATUS, &ok);
	if (ok) return o;
	if (!quiet) {
		char l[900] = "";

		glGetShaderInfoLog(o, sizeof l, NULL, l);
		fprintf(stderr, "%s\n", l);
	}
	return 0;
}

static GLuint build(const char *ver, const char *text, int quiet)
{
	GLuint a = stage(GL_VERTEX_SHADER, ver, "#define VERTEX\n", text, quiet);
	GLuint b = a ? stage(GL_FRAGMENT_SHADER, ver,
	                     "precision highp float;\nprecision highp int;\n#define FRAGMENT\n", text, quiet) : 0;
	GLuint p;

	if (!b) return 0;
	p = glCreateProgram();
	glAttachShader(p, a);
	glAttachShader(p, b);
	glBindAttribLocation(p, 0, "VertexCoord");
	glBindAttribLocation(p, 1, "TexCoord");
	glLinkProgram(p);
	return p;
}

static double now_ms(void)
{
	struct timespec t;

	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}

int main(int argc, char **argv)
{
	static const int sizes[3][2] = { { 640, 480 }, { 960, 720 }, { 1440, 1080 } };
	static const float pos[8] = { -1, -1, 1, -1, -1, 1, 1, 1 }, src[8] = { 0, 1, 1, 1, 0, 0, 1, 0 };
	static const float id[16] = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 };
	const int sw = 256, sh = 224;
	EGLint cfg_attr[] = { EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_NONE };
	EGLint ctx_attr[] = { EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE };
	EGLDisplay d = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, NULL);
	EGLConfig cfg;
	EGLint n;
	unsigned char *frame = malloc((size_t)(sw * sh * 2));
	GLuint tex;
	int i, l, s;

	eglInitialize(d, NULL, NULL);
	eglBindAPI(EGL_OPENGL_ES_API);
	eglChooseConfig(d, cfg_attr, &cfg, 1, &n);
	eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, eglCreateContext(d, cfg, EGL_NO_CONTEXT, ctx_attr));
	printf("%s\n", glGetString(GL_RENDERER));
	for (i = 0; i < sw * sh * 2; i++) frame[i] = (unsigned char)(i * 37);
	glGenTextures(1, &tex);
	glBindTexture(GL_TEXTURE_2D, tex);
	glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
	glTexImage2D(GL_TEXTURE_2D, 0, GL_RGB565, sw, sh, 0, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, frame);
	glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, pos);
	glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 0, src);
	glEnableVertexAttribArray(0);
	glEnableVertexAttribArray(1);
	for (l = 1; l < argc; l++) {
		char *text = read_file(argv[l]);
		const char *base = strrchr(argv[l], '/');
		GLuint p;
		GLint filter;

		if (!text) {
			printf("%s missing\n", argv[l]);
			continue;
		}
		p = build("#version 300 es\n", text, 1);
		if (!p) p = build("#version 100\n", text, 0);
		if (!p) {
			printf("%s BUILD FAIL\n", argv[l]);
			continue;
		}
		printf("%-26s", base ? base + 1 : argv[l]);
		glUseProgram(p);
		filter = !strncmp(text, "//look linear", 13) ? GL_LINEAR : GL_NEAREST;
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
		glUniformMatrix4fv(glGetUniformLocation(p, "MVPMatrix"), 1, GL_FALSE, id);
		glUniform2f(glGetUniformLocation(p, "TextureSize"), (float)sw, (float)sh);
		glUniform2f(glGetUniformLocation(p, "InputSize"), (float)sw, (float)sh);
		glUniform2f(glGetUniformLocation(p, "OrigInputSize"), (float)sw, (float)sh);
		glUniform1i(glGetUniformLocation(p, "Texture"), 0);
		glUniform1i(glGetUniformLocation(p, "FrameDirection"), 1);
		for (s = 0; s < 3; s++) {
			int W = sizes[s][0], H = sizes[s][1], k, runs = 60;
			double best = 1e9, total = 0;
			GLuint fb, col;

			glGenFramebuffers(1, &fb);
			glBindFramebuffer(GL_FRAMEBUFFER, fb);
			glGenTextures(1, &col);
			glActiveTexture(GL_TEXTURE1);
			glBindTexture(GL_TEXTURE_2D, col);
			glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, W, H, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
			glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, col, 0);
			glActiveTexture(GL_TEXTURE0);
			glViewport(0, 0, W, H);
			glUniform2f(glGetUniformLocation(p, "OutputSize"), (float)W, (float)H);
			for (k = 0; k < runs; k++) {
				double t0, e;

				glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, sw, sh, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, frame);
				glClear(GL_COLOR_BUFFER_BIT);
				t0 = now_ms();
				glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
				glFinish();
				e = now_ms() - t0;
				if (k > 10) { /* the GPU's clock has had time to rise */
					total += e;
					if (e < best) best = e;
				}
			}
			printf(" %6.2f(%5.2f)", total / (runs - 11), best);
			glDeleteFramebuffers(1, &fb);
			glDeleteTextures(1, &col);
		}
		printf("\n");
		fflush(stdout);
		free(text);
	}
	return 0;
}

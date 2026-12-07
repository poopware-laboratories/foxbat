/* gpu-test: can the graphics chip draw on the screen's memory, the way Chrome has it do? Says which chip, and succeeds if it can.
 * The screen and the chip are separate devices on a Mac. This makes a picture in the screen's memory, has the chip fill it, and looks.
 * --any: a chip that is really the processor will do.
 * --virtual: a virtual machine's display, which is the chip too. Ask it what it drew, because it draws in the host's memory. Chrome needs OpenGL ES 3 with 4 samples per pixel there. */
#include <dlfcn.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

struct create { uint32_t height, width, bpp, flags, handle, pitch; uint64_t size; };
struct map { uint32_t handle, pad; uint64_t offset; };
struct prime { uint32_t handle, flags; int32_t fd; };
#define CREATE _IOWR('d', 0xB2, struct create)
#define MAP _IOWR('d', 0xB3, struct map)
#define EXPORT _IOWR('d', 0x2d, struct prime)
#define SIZE 256

typedef void *(*get_t)(const char *);
static get_t get;
static int fail(const char *what) { printf("%s\n", what); return 1; }
#define GL(ret, name, ...) ret (*name)(__VA_ARGS__) = (ret (*)(__VA_ARGS__))get(#name); if (!name) return fail("missing " #name)

int main(int argc, char **argv)
{
	int any = argc > 1 && !strcmp(argv[1], "--any"), virtual = argc > 1 && !strcmp(argv[1], "--virtual"), card = -1, i, major, minor, config_count;
	char path[32];
	struct create c = { .height = SIZE, .width = SIZE, .bpp = 32 };
	struct map m = { 0 };
	struct prime p = { .flags = O_CLOEXEC | O_RDWR, .fd = -1 };
	uint32_t *pixels;
	void *lib = dlopen("libEGL.so.1", RTLD_NOW | RTLD_GLOBAL), *display, *context, *image, *config;

	/* The first device that can show pictures. The graphics chip alone can't. */
	for (i = 0; i < 8; i++) {
		snprintf(path, sizeof path, "/dev/dri/card%d", i);
		if ((card = open(path, O_RDWR | O_CLOEXEC)) < 0)
			continue;
		if (!ioctl(card, CREATE, &c))
			break;
		close(card);
		card = -1;
	}
	if (card < 0)
		return fail("no screen");
	p.handle = m.handle = c.handle;
	if (ioctl(card, EXPORT, &p) || ioctl(card, MAP, &m))
		return fail("the screen's memory can't be shared");
	pixels = mmap(0, c.size, PROT_READ | PROT_WRITE, MAP_SHARED, card, m.offset);
	if (pixels == MAP_FAILED)
		return fail("the screen's memory can't be read");
	memset(pixels, 0, c.size);

	if (!lib || !(get = (get_t)dlsym(lib, "eglGetProcAddress")))
		return fail("no OpenGL");
	GL(void *, eglGetPlatformDisplayEXT, unsigned, void *, const int *);
	GL(unsigned, eglInitialize, void *, int *, int *);
	GL(unsigned, eglBindAPI, unsigned);
	GL(unsigned, eglChooseConfig, void *, const int *, void **, int, int *);
	GL(void *, eglCreateContext, void *, void *, void *, const int *);
	GL(unsigned, eglMakeCurrent, void *, void *, void *, void *);
	GL(void *, eglCreateImageKHR, void *, void *, unsigned, void *, const int *);
	display = eglGetPlatformDisplayEXT(0x31DD /* surfaceless */, 0, 0);
	if (!display || !eglInitialize(display, &major, &minor) || !eglBindAPI(0x30A0 /* OpenGL ES */))
		return fail("OpenGL doesn't start");
	int want[] = { 0x3040, 0x4, 0x3033, 0, 0x3038 }, version[] = { 0x3098, virtual ? 3 : 2, 0x3038 };
	if (!eglChooseConfig(display, want, &config, 1, &config_count) || !config_count || !(context = eglCreateContext(display, config, 0, version)) || !eglMakeCurrent(display, 0, 0, context))
		return fail("OpenGL doesn't start");
	GL(const char *, glGetString, unsigned);
	GL(void, glGenTextures, int, unsigned *);
	GL(void, glBindTexture, unsigned, unsigned);
	GL(void, glEGLImageTargetTexture2DOES, unsigned, void *);
	GL(void, glGenFramebuffers, int, unsigned *);
	GL(void, glBindFramebuffer, unsigned, unsigned);
	GL(void, glFramebufferTexture2D, unsigned, unsigned, unsigned, unsigned, int);
	GL(unsigned, glCheckFramebufferStatus, unsigned);
	GL(void, glViewport, int, int, int, int);
	GL(void, glClearColor, float, float, float, float);
	GL(void, glClear, unsigned);
	GL(void, glFinish, void);
	const char *name = glGetString(0x1F01);
	printf("%s\n", name ? name : "?");
	if (!any && (!name || strstr(name, "llvmpipe") || strstr(name, "softpipe") || strstr(name, "swrast")))
		return fail("the processor does the drawing");
	int about[] = { 0x3057, SIZE, 0x3056, SIZE, 0x3271, 0x34325258 /* XR24 */, 0x3272, p.fd, 0x3273, 0, 0x3274, (int)c.pitch, 0x3038 };
	if (!(image = eglCreateImageKHR(display, 0, 0x3270 /* dma-buf */, 0, about)))
		return fail("the chip can't reach the screen's memory");
	unsigned texture, frame;
	glGenTextures(1, &texture); glBindTexture(0x0DE1, texture); glEGLImageTargetTexture2DOES(0x0DE1, image);
	glGenFramebuffers(1, &frame); glBindFramebuffer(0x8D40, frame); glFramebufferTexture2D(0x8D40, 0x8CE0, 0x0DE1, texture, 0);
	if (glCheckFramebufferStatus(0x8D40) != 0x8CD5)
		return fail("the chip can't draw on the screen's memory");
	glViewport(0, 0, SIZE, SIZE); glClearColor(1, 0.4f, 0, 1);
	if (virtual) {
		GL(void, glGetIntegerv, unsigned, int *);
		GL(void, glGenRenderbuffers, int, unsigned *);
		GL(void, glBindRenderbuffer, unsigned, unsigned);
		GL(void, glRenderbufferStorageMultisample, unsigned, int, unsigned, int, int);
		GL(void, glFramebufferRenderbuffer, unsigned, unsigned, unsigned, unsigned);
		GL(void, glBlitFramebuffer, int, int, int, int, int, int, int, int, unsigned, unsigned);
		GL(void, glReadPixels, int, int, int, int, unsigned, unsigned, void *);
		GL(unsigned, glGetError, void);
		GL(void, glTexImage2D, unsigned, int, int, int, int, int, unsigned, unsigned, const void *);
		unsigned smooth, smooth_frame, plain, plain_frame;
		int samples = 0;
		glGetIntegerv(0x8D57, &samples);
		if (samples < 4)
			return fail("too few samples");
		glClear(0x4000);                /* the screen's memory */
		glGenRenderbuffers(1, &smooth); glBindRenderbuffer(0x8D41, smooth); glRenderbufferStorageMultisample(0x8D41, 4, 0x8058, SIZE, SIZE);
		glGenFramebuffers(1, &smooth_frame); glBindFramebuffer(0x8D40, smooth_frame); glFramebufferRenderbuffer(0x8D40, 0x8CE0, 0x8D41, smooth);
		if (glCheckFramebufferStatus(0x8D40) != 0x8CD5)
			return fail("no samples");
		glClear(0x4000);                /* the samples, and from there to a picture of its own */
		glGenTextures(1, &plain); glBindTexture(0x0DE1, plain); glTexImage2D(0x0DE1, 0, 0x8058, SIZE, SIZE, 0, 0x1908, 0x1401, 0);
		glGenFramebuffers(1, &plain_frame); glBindFramebuffer(0x8CA9, plain_frame); glFramebufferTexture2D(0x8CA9, 0x8CE0, 0x0DE1, plain, 0);
		glBlitFramebuffer(0, 0, SIZE, SIZE, 0, 0, SIZE, SIZE, 0x4000, 0x2600);
		for (i = 0; i < SIZE * 2; i++) {
			unsigned char got[4] = { 0 };
			glBindFramebuffer(0x8D40, i % 2 ? plain_frame : frame);
			glReadPixels(i / 2, i / 2, 1, 1, 0x1908, 0x1401, got);
			if (glGetError() || got[0] != 0xff || got[1] != 0x66 || got[2]) {
				printf("drew %02x%02x%02x instead of ff6600\n", got[0], got[1], got[2]);
				return 1;
			}
			i += 50;
		}
		return 0;
	}
	glClear(0x4000); glFinish();
	for (i = 0; i < SIZE; i += 51) {
		uint32_t got = pixels[i * (c.pitch / 4) + i] & 0xffffff;
		if (got != 0xff6600) {
			printf("drew %06x instead of ff6600\n", got);
			return 1;
		}
	}
	return 0;
}

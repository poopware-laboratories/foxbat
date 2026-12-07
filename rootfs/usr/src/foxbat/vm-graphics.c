/* Loaded into Chrome in a virtual machine whose display can draw (virtio-gpu with virgl, which is UTM's usual one).
 * Chrome only starts if OpenGL can smooth edges with 4 samples per pixel. UTM's can't, so say it can, and
 * have it use 1. Edges that Chrome would smooth this way are jagged.
 * With FOXBAT_GRAPHICS=off, the display seems to be one that can't draw, and the processor does it. */
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>

struct getparam { uint64_t param, value; };
struct get_caps { uint32_t id, version; uint64_t address; uint32_t size, pad; };
struct resource_create { uint32_t target, format, bind, width, height, depth, array_size, last_level, samples, flags, bo, handle, size, stride; };
#define GETPARAM _IOWR('d', 0x43, struct getparam)
#define RESOURCE_CREATE _IOWR('d', 0x44, struct resource_create)
#define GET_CAPS _IOWR('d', 0x49, struct get_caps)
#define MAX_SAMPLES 71          /* where it is in virgl's list of what the display can do */

/* libdrm's function, through which all of OpenGL and libgbm reach the display. These requests are virtio-gpu's alone: the two programs that make them have checked. */
__attribute__((visibility("default"))) int drmIoctl(int fd, unsigned long request, void *arg)
{
	static int off = -1, few;
	struct resource_create *r = arg;
	uint32_t samples = 0;
	int ret;

	if (off < 0) {
		const char *s = getenv("FOXBAT_GRAPHICS");
		off = s && !strcmp(s, "off");
	}
	request = (uint32_t)request;
	if (request == RESOURCE_CREATE && few) {
		samples = r->samples;
		r->samples = 0;
	}
	do
		ret = ioctl(fd, request, arg);
	while (ret == -1 && (errno == EINTR || errno == EAGAIN));
	if (request == RESOURCE_CREATE && few)
		r->samples = samples;
	if (ret)
		return ret;
	if (request == GETPARAM && off)
		*(int32_t *)(uintptr_t)((struct getparam *)arg)->value = 0;
	if (request == GET_CAPS) {
		struct get_caps *c = arg;
		uint32_t *caps = (uint32_t *)(uintptr_t)c->address;
		if ((c->id == 1 || c->id == 2) && c->size >= 308 && caps[MAX_SAMPLES] < 4) {
			caps[MAX_SAMPLES] = 4;
			few = 1;
		}
	}
	return 0;
}

/* Chrome treats a virtual machine's absolute pointer as a touchscreen, which has no cursor.
 * Re-send its events as a drawing tablet (visible cursor, hover) plus a wheel-only mouse. */
#include <errno.h>
#include <fcntl.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
#define BIT(a, n) ((a[(n) / 8] >> ((n) % 8)) & 1)

static void emit(int fd, int t, int c, int v)
{
	struct input_event e = { .type = t, .code = c, .value = v };
	if (write(fd, &e, sizeof e) < 0)
		_exit(1);
}

static int make(const char *name, int pen, struct input_absinfo *ax, struct input_absinfo *ay)
{
	int fd = open("/dev/uinput", O_WRONLY | O_CLOEXEC);
	struct uinput_setup s = { .id = { BUS_VIRTUAL, 0x4642, pen ? 1 : 2, 1 } };
	if (fd < 0)
		return -1;
	snprintf(s.name, sizeof s.name, "%s", name);
	ioctl(fd, UI_SET_EVBIT, EV_KEY);
	if (pen) {
		int k[] = { BTN_TOOL_PEN, BTN_TOUCH, BTN_STYLUS, BTN_STYLUS2 };
		for (int i = 0; i < 4; i++)
			ioctl(fd, UI_SET_KEYBIT, k[i]);
		ioctl(fd, UI_SET_EVBIT, EV_ABS);
		struct uinput_abs_setup x = { ABS_X, *ax }, y = { ABS_Y, *ay };
		x.absinfo.resolution = y.absinfo.resolution = 100;
		ioctl(fd, UI_ABS_SETUP, &x);
		ioctl(fd, UI_ABS_SETUP, &y);
	} else {
		ioctl(fd, UI_SET_EVBIT, EV_REL);
		int r[] = { REL_X, REL_Y, REL_WHEEL, REL_HWHEEL };
		for (int i = 0; i < 4; i++)
			ioctl(fd, UI_SET_RELBIT, r[i]);
		ioctl(fd, UI_SET_KEYBIT, BTN_LEFT);
		ioctl(fd, UI_SET_KEYBIT, BTN_RIGHT);
		ioctl(fd, UI_SET_KEYBIT, BTN_MIDDLE);
	}
	/* Chrome distrusts two devices on one port. */
	ioctl(fd, UI_SET_PHYS, pen ? "foxbat-pen/input0" : "foxbat-mouse/input0");
	if (ioctl(fd, UI_DEV_SETUP, &s) || ioctl(fd, UI_DEV_CREATE))
		return -1;
	return fd;
}

int main(void)
{
	char path[64], name[128];
	/* At boot the tablet may take a moment to appear. */
	for (int i = 0, tries = 0; i < 32 || (++tries < 20 && !sleep(1) && !(i = 0)); i++) {
		snprintf(path, sizeof path, "/dev/input/event%d", i);
		int in = open(path, O_RDONLY | O_CLOEXEC);
		if (in < 0)
			continue;
		unsigned char ev[4] = { 0 };
		struct input_absinfo ax, ay;
		name[0] = 0;
		ioctl(in, EVIOCGNAME(sizeof name), name);
		ioctl(in, EVIOCGBIT(0, sizeof ev), ev);
		if (!strstr(name, "QEMU") || !strstr(name, "Tablet") || !BIT(ev, EV_ABS) ||
		    ioctl(in, EVIOCGABS(ABS_X), &ax) || ioctl(in, EVIOCGABS(ABS_Y), &ay)) {
			close(in);
			continue;
		}
		int pen = make("Foxbat pointer", 1, &ax, &ay), whl = make("Foxbat wheel", 0, 0, 0);
		if (pen < 0 || whl < 0 || ioctl(in, EVIOCGRAB, 1)) {
			perror("foxbat-pointer");
			return 1;
		}
		int down = 0;
		long last = 0;
		struct input_event e;
		while (read(in, &e, sizeof e) == sizeof e) {
			/* Chrome only follows a pen it saw arrive, and it restarts at every sign-out. So let
			 * the pen leave and arrive again whenever it has been still for a moment. */
			if (!down && e.input_event_sec - last >= 2) {
				emit(pen, EV_KEY, BTN_TOOL_PEN, 0);
				emit(pen, EV_SYN, SYN_REPORT, 0);
				emit(pen, EV_KEY, BTN_TOOL_PEN, 1);
			}
			last = e.input_event_sec;
			if (e.type == EV_KEY) {
				if (e.value != 2)
					down += e.value ? 1 : -1;
				/* Chrome keeps the pen's side buttons for itself, so right-clicks come from the mouse. */
				if (e.code == BTN_LEFT)
					emit(pen, EV_KEY, BTN_TOUCH, e.value);
				else
					emit(whl, EV_KEY, e.code, e.value);
			} else if (e.type == EV_ABS)
				emit(pen, EV_ABS, e.code, e.value);
			else if (e.type == EV_REL)
				emit(whl, EV_REL, e.code, e.value);
			else if (e.type == EV_SYN) {
				emit(pen, EV_SYN, SYN_REPORT, 0);
				emit(whl, EV_SYN, SYN_REPORT, 0);
			}
		}
		return 1;
	}
	for (;;)
		pause();
}

/* The first program on Foxbat's ISO: finds the disc, opens the system on it and starts the installer. */
#include <dirent.h>
#include <fcntl.h>
#include <linux/loop.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

static void module(const char *path) {
	int fd = open(path, O_RDONLY | O_CLOEXEC);
	if (fd >= 0) { syscall(SYS_finit_module, fd, "", 0); close(fd); }
}

static int disc(void) {
	DIR *d = opendir("/sys/class/block");
	struct dirent *e;
	while (d && (e = readdir(d))) {
		char dev[300];
		if (e->d_name[0] == '.' || !strncmp(e->d_name, "loop", 4) || !strncmp(e->d_name, "ram", 3) || !strncmp(e->d_name, "zram", 4)) continue;
		snprintf(dev, sizeof dev, "/dev/%s", e->d_name);
		if (mount(dev, "/iso", "iso9660", MS_RDONLY, "")) continue;
		if (!access("/iso/foxbat/root.squashfs", R_OK)) { closedir(d); return 1; }
		umount("/iso");
	}
	if (d) closedir(d);
	return 0;
}

static int fail(const char *what) {
	for (;;) { printf("\n  Foxbat's installer couldn't start: %s\n  Turn the computer off and try again.\n", what); fflush(stdout); sleep(3600); }
}

int main(void) {
	char loop[32];
	char *args[] = { "init", NULL };
	mkdir("/dev", 0755); mkdir("/sys", 0755); mkdir("/iso", 0755); mkdir("/new", 0755);
	mount("devtmpfs", "/dev", "devtmpfs", 0, "");
	mount("sysfs", "/sys", "sysfs", 0, "");
	dup2(open("/dev/console", O_RDWR), 1);
	module("/cdrom.ko"); module("/sr_mod.ko");
	int tries = 0;
	while (!disc()) { if (++tries > 300) fail("it can't find the disc."); usleep(200000); }
	int file = open("/iso/foxbat/root.squashfs", O_RDONLY | O_CLOEXEC), ctl = open("/dev/loop-control", O_RDWR | O_CLOEXEC);
	int n = ioctl(ctl, LOOP_CTL_GET_FREE);
	snprintf(loop, sizeof loop, "/dev/loop%d", n);
	int l = open(loop, O_RDONLY | O_CLOEXEC);
	if (file < 0 || n < 0 || l < 0 || ioctl(l, LOOP_SET_FD, file)) fail("it can't read the disc.");
	if (mount(loop, "/new", "squashfs", MS_RDONLY, "")) fail("the disc is damaged.");
	mount("/iso", "/new/mnt", NULL, MS_MOVE, NULL);		/* the installer looks at what's mounted to leave the disc alone */
	mount("/dev", "/new/dev", NULL, MS_MOVE, NULL);
	umount2("/sys", MNT_DETACH);
	if (chdir("/new") || mount(".", "/", NULL, MS_MOVE, NULL) || chroot(".") || chdir("/")) fail("it can't change to the new system.");
	execv("/usr/libexec/foxbat/installer/init", args);
	return fail("the installer is missing.");
}

/* pages-4k PROGRAM [ARGUMENT...]: run a program with 4 KB memory pages, where the kernel has bigger ones and can (Gravity Linux).
   Without a program, that's Chrome: for guests, ChromiumOS starts Chrome's command again with other arguments, and takes this for the command. */
#include <sys/personality.h>
#include <unistd.h>

#define CHROME "/opt/google/chrome/chrome"

int main(int argc, char **argv)
{
	int now = personality(0xffffffff);

	if (argc < 2)
		return 2;
	if (sysconf(_SC_PAGESIZE) > 4096 && now != -1)
		personality((unsigned)now | 0x40000000);	/* ADDR_PAGE_SIZE_4KB */
	if (argv[1][0] == '-') {
		argv[0] = CHROME;
		execv(CHROME, argv);
	} else
		execvp(argv[1], argv + 1);
	return 127;
}

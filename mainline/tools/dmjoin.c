// SPDX-License-Identifier: GPL-2.0
/*
 * Join block devices to one large device (device mapper, "linear"), so that
 * the system can use several partitions without a changed partition table.
 *
 * usage: dmjoin <name> <device>...      prints the path of the new device
 */
#include <errno.h>
#include <fcntl.h>
#include <linux/dm-ioctl.h>
#include <linux/fs.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>

#define SIZE 16384

static struct dm_ioctl *request(char *buf, const char *name)
{
	struct dm_ioctl *io = (void *)buf;

	memset(buf, 0, SIZE);
	io->version[0] = DM_VERSION_MAJOR;
	io->data_size = SIZE;
	io->data_start = sizeof(*io);
	strncpy(io->name, name, sizeof(io->name) - 1);
	return io;
}

static void die(const char *what)
{
	fprintf(stderr, "dmjoin: %s: %s\n", what, strerror(errno));
	exit(1);
}

int main(int argc, char **argv)
{
	static char buf[SIZE] __attribute__((aligned(8)));
	struct dm_ioctl *io;
	unsigned long long start = 0;
	char *p;
	int ctl, i;

	if (argc < 3 || argc > 10) {
		fprintf(stderr, "usage: dmjoin <name> <device>...\n");
		return 2;
	}
	ctl = open("/dev/mapper/control", O_RDWR);
	if (ctl < 0)
		die("/dev/mapper/control");

	io = request(buf, argv[1]);
	if (ioctl(ctl, DM_DEV_CREATE, io))
		die("create");

	io = request(buf, argv[1]);
	p = buf + sizeof(*io);
	for (i = 2; i < argc; i++) {
		struct dm_target_spec *t = (void *)p;
		unsigned long long bytes;
		struct stat st;
		int fd = open(argv[i], O_RDONLY);
		char *args = p + sizeof(*t);

		if (fd < 0 || fstat(fd, &st) || ioctl(fd, BLKGETSIZE64, &bytes))
			die(argv[i]);
		close(fd);
		t->sector_start = start;
		/* whole blocks of 4 KiB */
		t->length = bytes / 4096 * 8;
		strcpy(t->target_type, "linear");
		sprintf(args, "%u:%u 0", major(st.st_rdev), minor(st.st_rdev));
		start += t->length;
		p = args + (strlen(args) + 1 + 7) / 8 * 8;
		t->next = p - (char *)t;
		io->target_count++;
	}
	if (ioctl(ctl, DM_TABLE_LOAD, io))
		die("table");

	/* without the suspend flag this starts the device */
	io = request(buf, argv[1]);
	if (ioctl(ctl, DM_DEV_SUSPEND, io))
		die("start");
	printf("/dev/dm-%u\n", minor(io->dev));
	return 0;
}

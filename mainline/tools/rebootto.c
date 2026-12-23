/*
 * rebootto [bootloader|recovery]: restart into the given system, for the test
 * initramfs (busybox's reboot has no argument for it). Needs no C library:
 * clang --target=aarch64-linux-gnu -O2 -static -nostdlib -fuse-ld=lld -o rebootto rebootto.c
 */
static long sys(long n, long a, long b, long c, long d)
{
	register long x8 asm("x8") = n, x0 asm("x0") = a, x1 asm("x1") = b,
		      x2 asm("x2") = c, x3 asm("x3") = d;

	asm volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
	return x0;
}

__attribute__((used)) static void run(long *sp)
{
	const char *mode = sp[0] > 1 ? (const char *)sp[2] : "bootloader";

	sys(81, 0, 0, 0, 0);				/* sync */
	/* reboot(RESTART2, mode) */
	sys(142, 0xfee1deadL, 672274793, 0xa1b2c3d4L, (long)mode);
	sys(93, 1, 0, 0, 0);				/* exit */
	for (;;)
		;
}

__attribute__((naked, noreturn)) void _start(void)
{
	asm("mov x0, sp\n\tb run");
}

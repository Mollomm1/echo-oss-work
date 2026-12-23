#!/usr/bin/env python3
"""Build an Android boot image (header v0) for the ECHO Moon.

usage: mkboot.py <Image.gz-dtb> <ramdisk> <output.img> [extra command line]
"""
import hashlib, struct, sys

PAGE = 2048
kern, ramdisk = (open(f, "rb").read() for f in sys.argv[1:3])
# the bootloader starts the kernel in 64-bit mode when it finds this bootopt
cmdline = " ".join(["bootopt=64S3,32N2,64N2"] + sys.argv[4:]).encode()
# When it starts the installed image, the bootloader silently drops the rest.
# Fixed options belong in "bootargs" of the device tree of the phone.
assert len(cmdline) <= 99, "command line too long: %d" % len(cmdline)
sha = hashlib.sha1()
for part in (kern, ramdisk, b""):
    sha.update(part + struct.pack("<I", len(part)))
head = struct.pack("<8s10I16s512s32s", b"ANDROID!", len(kern), 0x40080000, len(ramdisk), 0x44000000,
                   0, 0x40F00000, 0x4E000000, PAGE, 0, 0, b"mainline", cmdline, sha.digest())
pad = lambda d: d + b"\0" * (-len(d) % PAGE)
out = pad(head) + pad(kern) + pad(ramdisk)
assert len(out) <= 16 << 20 or "--big" in sys.argv, "larger than the boot partition"
open(sys.argv[3], "wb").write(out)
print("%s: kernel %d, ramdisk %d, total %d" % (sys.argv[3], len(kern), len(ramdisk), len(out)))

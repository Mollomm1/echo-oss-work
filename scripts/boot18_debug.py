#!/usr/bin/env python3
"""Exchange the kernel of a boot image and add kernel options, for test starts from memory.

usage: boot18_debug.py <boot.img> <Image.gz-dtb> <output.img> [kernel option ...]     e.g. slub_debug=FZPU
"""
import hashlib
import struct
import sys

src, kernel, dst, *options = sys.argv[1:]
with open(src, 'rb') as f:
    d = f.read()
with open(kernel, 'rb') as f:
    kernel = f.read()
ksz, _, rsz, _, ssz, _, _, page = struct.unpack_from('<8I', d, 8)


def pad(n):
    return (n + page - 1) // page * page


r0 = page + pad(ksz)
ramdisk, second = d[r0:r0 + rsz], d[r0 + pad(rsz):r0 + pad(rsz) + ssz]
h = bytearray(d[:page])
struct.pack_into('<I', h, 8, len(kernel))
cmdline = b' '.join([bytes(h[64:576]).split(b'\0')[0], *(o.encode() for o in options)])
if len(cmdline) > 511:
    sys.exit('too many options')
h[64:576] = cmdline.ljust(512, b'\0')
sha = hashlib.sha1()
for part in (kernel, ramdisk, second):
    sha.update(part + struct.pack('<I', len(part)))
h[576:608] = sha.digest().ljust(32, b'\0')
with open(dst, 'wb') as f:
    f.write(bytes(h) + b''.join(p.ljust(pad(len(p)), b'\0') for p in (kernel, ramdisk, second)))
print(f'{dst}: {cmdline.decode()}')

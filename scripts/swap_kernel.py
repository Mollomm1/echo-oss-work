#!/usr/bin/env python3
"""Put another kernel into an Android boot image (header v0), keeping the rest.

usage: swap_kernel.py <boot.img> <Image.gz-dtb> <output.img> [name]
"""
import hashlib, struct, sys

src, kern, dst = sys.argv[1:4]
d = open(src, "rb").read()
k = open(kern, "rb").read()
assert d[:8] == b"ANDROID!"
ksz, _, rsz, _, ssz, _, _, page = struct.unpack_from("<8I", d, 8)
assert struct.unpack_from("<I", d, 40)[0] == 0, "image has a dt section or header version"
pad = lambda n: (n + page - 1) // page * page
r0 = page + pad(ksz)
ramdisk = d[r0:r0 + rsz]
second = d[r0 + pad(rsz):r0 + pad(rsz) + ssz]
h = bytearray(d[:page])
struct.pack_into("<I", h, 8, len(k))
if len(sys.argv) > 4:
    h[48:64] = sys.argv[4].encode()[:15].ljust(16, b"\0")
sha = hashlib.sha1()
for part in (k, ramdisk, second):
    sha.update(part)
    sha.update(struct.pack("<I", len(part)))
h[576:608] = sha.digest().ljust(32, b"\0")
out = bytes(h)
for part in (k, ramdisk, second):
    out += part.ljust(pad(len(part)), b"\0")
open(dst, "wb").write(out)
print("%s: kernel %d -> %d, ramdisk %d, total %d" % (dst, ksz, len(k), len(ramdisk), len(out)))

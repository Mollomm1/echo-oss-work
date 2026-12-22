#!/usr/bin/env python3
"""Make a boot image that does not check /system with dm-verity.

Usage: make_noverity_boot.py stock-boot.img output.img

Two changes to the stock image, everything else is kept byte for byte:
- fstab.mt6735: the "verify" flag of /system is blanked out (same length, so
  the cpio archive keeps its layout, owners and modes);
- header name: marks the image, and like any change to boot it stops
  install-recovery.sh from replacing TWRP.
"""
import gzip
import hashlib
import struct
import sys
import zlib

src, dst = sys.argv[1:]
img = open(src, "rb").read()
assert img[:8] == b"ANDROID!", "not a boot image"
ksize, _, rsize, _, ssize, _, _, page, dtsize = struct.unpack_from("<9I", img, 8)
assert ssize == 0 and dtsize == 0, "unexpected second/dt section"


def pad(data):
    return data + bytes(-len(data) % page)


def image_id(kernel, ramdisk):
    h = hashlib.sha1()
    for part in (kernel, ramdisk, b""):
        h.update(part + struct.pack("<I", len(part)))
    return h.digest()


kernel = img[page:page + ksize]
start = page + len(pad(kernel))
ramdisk = img[start:start + rsize]
assert img[576:596] == image_id(kernel, ramdisk), "header id does not match: corrupt image?"

cpio = zlib.decompress(ramdisk, 31)
old, new = b"/by-name/system /system ext4 ro wait,verify\n", b"/by-name/system /system ext4 ro wait       \n"
assert cpio.count(old) == 1 and len(old) == len(new)
ramdisk = gzip.compress(cpio.replace(old, new), 9, mtime=0)

header = bytearray(img[:page])
struct.pack_into("<I", header, 16, len(ramdisk))
header[48:64] = b"1491997169-rw".ljust(16, b"\0")
header[576:596] = image_id(kernel, ramdisk)
with open(dst, "wb") as f:
    f.write(bytes(header) + pad(kernel) + pad(ramdisk))
print(f"{dst}: ramdisk {rsize} -> {len(ramdisk)} bytes")

#!/usr/bin/env python3
"""Make a test copy of a boot image that allows adb from this computer before Android is set up.

usage: debug_boot.py <boot.img> <adbkey.pub> <output.img> [property=value ...]

Only for `fastboot boot` while bringing the system up. It contains the public key of this computer and
starts adb on every boot, so do not install or share it. The installed image keeps the usual questions.
With ro.audio.silent=1 the phone makes no sound at all.
"""
import gzip
import hashlib
import struct
import sys


def cpio(files):
    """newc archive; an archive appended to a ramdisk replaces files of the same name."""
    out = b''
    for i, (name, mode, data) in enumerate([*files, ('TRAILER!!!', 0, b'')]):
        n = name.encode() + b'\0'
        out += b'070701' + b''.join(b'%08X' % v for v in (
            i + 900000, mode, 0, 0, 1, 0, len(data), 0, 0, 0, 0, len(n), 0)) + n
        out += b'\0' * (-len(out) % 4) + data
        out += b'\0' * (-len(out) % 4)
    return out


def read_cpio(b, want):
    o = 0
    while b[o:o + 6] == b'070701':
        f = [int(b[o + 6 + 8 * i:o + 14 + 8 * i], 16) for i in range(13)]
        name = b[o + 110:o + 109 + f[11]].decode()
        start = (o + 110 + f[11] + 3) // 4 * 4
        if name == want:
            return b[start:start + f[6]]
        if name == 'TRAILER!!!':
            break
        o = (start + f[6] + 3) // 4 * 4
    sys.exit(want + ' not found in the ramdisk')


def main():
    src, key, dst, *extra = sys.argv[1:]
    with open(src, 'rb') as f:
        d = f.read()
    with open(key, 'rb') as f:
        key = f.read()
    ksz, _, rsz, _, ssz, _, _, page = struct.unpack_from('<8I', d, 8)

    def pad(n):
        return (n + page - 1) // page * page
    r0 = page + pad(ksz)
    kernel, ramdisk = d[page:page + ksz], d[r0:r0 + rsz]
    second = d[r0 + pad(rsz):r0 + pad(rsz) + ssz]
    files = gzip.decompress(ramdisk)
    prop = [x for x in read_cpio(files, 'default.prop').decode().splitlines()
            if not x.startswith('persist.sys.usb.config=')] + ['persist.sys.usb.config=mtp,adb', *extra, '']
    files += b'\0' * (-len(files) % 512)
    files += cpio([('adb_keys', 0o100644, key), ('default.prop', 0o100644, '\n'.join(prop).encode())])
    ramdisk = gzip.compress(files, 6)
    h = bytearray(d[:page])
    struct.pack_into('<I', h, 16, len(ramdisk))
    sha = hashlib.sha1()
    for part in (kernel, ramdisk, second):
        sha.update(part + struct.pack('<I', len(part)))
    h[576:608] = sha.digest().ljust(32, b'\0')
    with open(dst, 'wb') as f:
        f.write(bytes(h) + b''.join(p.ljust(pad(len(p)), b'\0') for p in (kernel, ramdisk, second)))
    print(f'{dst}: ramdisk {rsz} -> {len(ramdisk)}')


main()

#!/usr/bin/env python3
"""Collect the stock files LineageOS 18.1 or 20 needs into a vendor tree.

usage: extract_blobs18.py <unpacked stock system> <kernel Image.gz-dtb> <output directory> [18.1|20]

Copies everything named in lineage-18.1/proprietary-files.txt. The stock drivers and services were built for
Android 7 and keep using its libraries: those are found by following the dependencies and go to
vendor/lib*/stock7, where only the stock files see them (lineage-*/patches/system_linkerconfig.patch). Android 7's
libbinder is replaced by the one from scripts/build_stock_binder.sh, which speaks the binder dialect of Android 11
and 13. Version 20 also takes the camera libraries of scripts/build_camera_sensors.sh.
lineage-18.1/blob-patches.txt lists changes to single functions.
"""
import os
import re
import shutil
import struct
import subprocess
import sys

VENDOR = 'vendor/echo/V4701_FR1'
HERE = os.path.dirname(os.path.abspath(__file__))
# These always come from the installed Android: the C library, logging, and the OpenGL front end of the process.
# Keep in sync with kSharedLibs in the linkerconfig patch.
SHARED = {'libc.so', 'libm.so', 'libdl.so', 'liblog.so', 'libstdc++.so', 'libz.so',
          'libEGL.so', 'libGLESv1_CM.so', 'libGLESv2.so'}
LOG_SYMBOLS = {'18.1': 'system/core/liblog/liblog.map.txt', '20': 'system/logging/liblog/liblog.map.txt'}
VERSION = sys.argv[4] if len(sys.argv) > 4 else '18.1'
if len(sys.argv) < 4 or VERSION not in LOG_SYMBOLS:
    sys.exit(__doc__)
if VERSION == '20':
    # The camera driver and Android's service hand each other these structures, which Android 8 changed
    SHARED.add('libcamera_metadata.so')


def elf_class(path):
    with open(path, 'rb') as f:
        head = f.read(5)
    return None if head[:4] != b'\x7fELF' else 'lib64' if head[4] == 2 else 'lib'


def needed(path):
    out = subprocess.run(['readelf', '-dW', path], capture_output=True, text=True, check=True).stdout
    return [line.split('[')[1].split(']')[0] for line in out.splitlines() if '(NEEDED)' in line]


class Symbols:
    """The dynamic symbols of a library, to change single entries in place."""

    def __init__(self, path):
        self.path = path
        with open(path, 'rb') as f:
            self.b = b = bytearray(f.read())
        self.wide = w = b[4] == 2
        shoff, = struct.unpack_from('<Q' if w else '<I', b, 40 if w else 32)
        size, count = struct.unpack_from('<HH', b, 58 if w else 46)
        sections = [struct.unpack_from('<IIQQQQII' if w else '<IIIIIIII', b, shoff + i * size) for i in range(count)]
        dynsym = next(s for s in sections if s[1] == 11)
        self.versions = next(s[4] for s in sections if s[1] == 0x6fffffff)
        self.entries, names, self.size = dynsym[4], sections[dynsym[6]][4], 24 if w else 16
        self.index = {}
        for i in range(1, dynsym[5] // self.size):
            start = names + struct.unpack_from('<I', b, self.entries + i * self.size)[0]
            self.index[b[start:b.index(0, start)].decode()] = i

    def drop_version(self, name):
        """Let an import match any version. Android 11 moved some functions to a newer version label."""
        struct.pack_into('<H', self.b, self.versions + 2 * self.index[name], 1)

    def is_defined(self, name):
        i = self.index.get(name)
        return i and self.b[self.entries + i * self.size + (6 if self.wide else 14)] != 0

    def make_import(self, name):
        """Turn a function of this library into an import, so that everybody uses the one of another library."""
        o = self.entries + self.index[name] * self.size
        if self.wide:
            struct.pack_into('<HQQ', self.b, o + 6, 0, 0, 0)
        else:
            struct.pack_into('<II', self.b, o + 4, 0, 0)
            struct.pack_into('<H', self.b, o + 14, 0)

    def save(self):
        with open(self.path, 'wb') as f:
            f.write(self.b)


def adapt_libraries(directory):
    selinux = Symbols(os.path.join(directory, 'libselinux.so'))
    selinux.drop_version('__system_properties_init')
    selinux.save()
    # libcutils contains a copy of Android 7's log functions, with a socket and a file of their own. zygote stops
    # when it finds sockets it does not know, so let the stock drivers use the log library of the process.
    with open(os.path.join(HERE, '../tools/lineage-' + VERSION, LOG_SYMBOLS[VERSION])) as f:
        log = re.findall(r'^\s+(\w+);', f.read(), re.M)
    cutils = Symbols(os.path.join(directory, 'libcutils.so'))
    for symbol in filter(cutils.is_defined, log):
        cutils.make_import(symbol)
    cutils.save()


def patch(root):
    """Apply blob-patches.txt, each change only if the expected bytes are there."""
    with open(os.path.join(HERE, '../lineage-18.1/blob-patches.txt')) as f:
        changes = [line.split() for line in f if line.strip() and line[0] != '#']
    for path, offset, old, new in changes:
        offset, old, new = int(offset, 16), bytes.fromhex(old), bytes.fromhex(new)
        with open(os.path.join(root, path), 'r+b') as f:
            f.seek(offset)
            if len(old) != len(new) or f.read(len(old)) != old:
                sys.exit(f'{path}: unexpected bytes at {offset:#x}, not patched')
            f.seek(offset)
            f.write(new)


def main():
    stock, kernel, out = sys.argv[1:4]
    with open(os.path.join(HERE, '../lineage-18.1/proprietary-files.txt')) as f:
        paths = [line.strip() for line in f if line.strip() and line[0] != '#']
    missing = [p for p in paths if not os.path.isfile(os.path.join(stock, p))]
    if missing:
        sys.exit('not in the stock system: ' + ' '.join(missing))

    install, seen = {}, set()
    for p in paths:
        install[p] = p.replace('vendor/bin/', 'vendor/bin/stock7/')
    queue = [p for p in paths if elf_class(os.path.join(stock, p))]
    while queue:
        p = queue.pop()
        if p in seen:
            continue
        seen.add(p)
        bits = elf_class(os.path.join(stock, p))
        for n in needed(os.path.join(stock, p)):
            if n in SHARED:
                continue
            for q in (f'vendor/{bits}/{n}', f'{bits}/{n}'):
                if os.path.isfile(os.path.join(stock, q)):
                    if q not in install:
                        install[q] = q if q.startswith('vendor/') else f'vendor/{bits}/stock7/{n}'
                    queue.append(q)
                    break
            else:
                sys.exit(f'{p} needs {n}, which the stock system does not have')

    target = os.path.join(out, 'proprietary')
    if os.path.isdir(target):
        shutil.rmtree(target)
    for src, dst in install.items():
        os.makedirs(os.path.dirname(os.path.join(target, dst)), exist_ok=True)
        shutil.copyfile(os.path.join(stock, src), os.path.join(target, dst))
    for bits in ('lib', 'lib64'):
        adapt_libraries(os.path.join(target, 'vendor', bits, 'stock7'))
        shutil.copyfile(os.path.join(HERE, '../out/stock-binder', bits, 'libbinder.so'),
                        os.path.join(target, 'vendor', bits, 'stock7/libbinder.so'))
    patch(target)
    if VERSION == '20':
        camera = os.path.join(HERE, '../out/stock-camera')
        for n in os.listdir(camera):
            install[n] = f'vendor/lib/{n}'
            shutil.copyfile(os.path.join(camera, n), os.path.join(target, install[n]))
    shutil.copyfile(kernel, os.path.join(out, 'Image.gz-dtb'))
    with open(os.path.join(out, 'V4701_FR1-vendor.mk'), 'w') as f:
        f.write('# Generated by scripts/extract_blobs18.py\nPRODUCT_COPY_FILES += \\\n')
        f.write(' \\\n'.join(f'    {VENDOR}/proprietary/{p}:system/{p}' for p in sorted(set(install.values()))) + '\n')
    n7 = [d for d in install.values() if '/stock7/' in d and '/lib' in d]
    print(f'{len(set(install.values()))} files copied to {out}, {len(n7)} of them libraries of Android 7')


main()

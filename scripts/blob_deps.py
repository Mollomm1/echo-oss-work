#!/usr/bin/env python3
"""List the proprietary files LineageOS needs from the stock system, with everything they load.

usage: blob_deps.py <unpacked stock system> <file with starting paths>

Follows the libraries each file links to and vendor libraries it names in its strings (dlopen).
Prints vendor files to add, and the libraries that LineageOS itself must provide.
"""
import os
import re
import struct
import sys
from collections import defaultdict


def elf(path):
    """(64-bit?, needed libraries, all bytes) of an ELF file, or None."""
    b = open(path, 'rb').read()
    if b[:4] != b'\x7fELF':
        return None
    w = b[4] == 2
    phoff, = struct.unpack_from('<Q' if w else '<I', b, 32 if w else 28)
    size, count = struct.unpack_from('<HH', b, 54 if w else 42)
    load, dyn = [], None
    for i in range(count):
        o = phoff + i * size
        if w:
            t, _, off, va, _, fs = struct.unpack_from('<IIQQQQ', b, o)
        else:
            t, off, va, _, fs = struct.unpack_from('<IIIII', b, o)
        if t == 1:
            load.append((va, off, fs))
        if t == 2:
            dyn = off, fs
    need, strtab = [], 0
    if dyn:
        for o in range(dyn[0], dyn[0] + dyn[1], 16 if w else 8):
            tag, val = struct.unpack_from('<QQ' if w else '<II', b, o)
            if tag == 1:
                need.append(val)
            if tag == 5:
                strtab = next(val - va + off for va, off, fs in load if va <= val < va + fs)
    return w, [b[strtab + n:b.index(b'\0', strtab + n)].decode() for n in need], b


def main():
    root, start = sys.argv[1].rstrip('/') + '/', open(sys.argv[2]).read().split()
    todo, seen, outside, why = list(start), set(start), defaultdict(set), {}
    vendor = {d: set(os.listdir(root + d)) for d in ('vendor/lib', 'vendor/lib64')}
    while todo:
        f = todo.pop()
        e = elf(root + f) if os.path.isfile(root + f) else None
        if not e:
            continue
        w, need, data = e
        d = 'vendor/lib64' if w else 'vendor/lib'
        named = {m.decode() for m in re.findall(rb'lib[\w.+-]+\.so', data)} & vendor[d]
        for n in set(need) | named:
            if n in vendor[d]:
                p = d + '/' + n
                if p not in seen:
                    seen.add(p)
                    why[p] = f
                    todo.append(p)
            else:
                outside[n].add(f)
    print('\n'.join('add %s   (used by %s)' % (p, why[p]) for p in sorted(why)))
    print('LineageOS must provide:', *('%s%s' % (n, '' if os.path.exists(root + 'lib64/' + n) or os.path.exists(root + 'lib/' + n)
                                             else ' (NOT IN STOCK, used by %s)' % sorted(outside[n])[0]) for n in sorted(outside)))


main()

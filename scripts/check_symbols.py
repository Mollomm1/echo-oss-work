#!/usr/bin/env python3
"""Check like the dynamic linker whether all libraries and symbols of a system image can be resolved.

usage: check_symbols.py <system directory> [BoardConfig.mk with LINKER_FORCED_SHIM_LIBS] [list of files]

Without a list, every program and library is checked. A symbol counts as found when the file itself, a
library it links to (directly or not) or a shim of those libraries has it. Plug-ins may also use symbols
of the program that loads them, so libraries are listed together with a library that has the symbol.
"""
import os
import re
import struct
import sys
from collections import defaultdict
from functools import lru_cache

ROOT = sys.argv[1].rstrip('/') if len(sys.argv) > 1 else sys.exit(__doc__)
SUBDIRS = ('{l}', 'vendor/{l}', '{l}/hw', 'vendor/{l}/hw', 'vendor/{l}/egl', '{l}/egl')


@lru_cache(None)
def elf(path):
    """(64-bit?, needed, undefined symbols, defined symbols) or None."""
    with open(path, 'rb') as f:
        b = f.read()
    if b[:4] != b'\x7fELF':
        return None
    w = b[4] == 2
    shoff, = struct.unpack_from('<Q' if w else '<I', b, 40 if w else 32)
    entsize, count = struct.unpack_from('<HH', b, 58 if w else 46)
    sections = []
    for i in range(count):
        o = shoff + i * entsize
        if w:
            _, t, _, _, off, size, link, _, _, es = struct.unpack_from('<IIQQQQIIQQ', b, o)
        else:
            _, t, _, _, off, size, link, _, _, es = struct.unpack_from('<IIIIIIIIII', b, o)
        sections.append((t, off, size, link, es))

    def text(table, o):
        s = sections[table][1] + o
        return b[s:b.index(b'\0', s)].decode('latin1')

    need, undefined, defined = [], set(), set()
    for t, off, size, link, es in sections:
        if t == 6:  # dynamic
            for o in range(off, off + size, 16 if w else 8):
                tag, val = struct.unpack_from('<QQ' if w else '<II', b, o)
                if tag == 0:
                    break
                if tag == 1:
                    need.append(text(link, val))
        if t == 11:  # dynsym
            for o in range(off + es, off + size, es):
                if w:
                    name, info, _, shndx = struct.unpack_from('<IBBH', b, o)
                else:
                    name, _, _, info, _, shndx = struct.unpack_from('<IIIBBH', b, o)
                if shndx:
                    defined.add(text(link, name))
                elif info >> 4 == 1:  # global, not weak
                    undefined.add(text(link, name))
    return w, tuple(need), undefined, defined


@lru_cache(None)
def find(name, wide):
    for d in SUBDIRS:
        p = os.path.join(ROOT, d.format(l='lib64' if wide else 'lib'), name)
        if os.path.isfile(p):
            return p


def shims(config):
    r = defaultdict(list)
    if config:
        with open(config) as f:
            for m in re.finditer(r'(/system/[^|\s:=]+)\|([^:\s]+)', f.read()):
                r[ROOT + m[1][len('/system'):]].append(m[2])
    return r


def main():
    extra = shims(sys.argv[2] if len(sys.argv) > 2 else None)
    if len(sys.argv) > 3:
        with open(sys.argv[3]) as f:
            files = [os.path.join(ROOT, x.strip()) for x in f if x.strip() and x[0] != '#']
    else:
        files = [os.path.join(d, x) for d, _, names in os.walk(ROOT) for x in names
                 if re.search(r'/(bin|xbin|lib|lib64)(/|$)', d)]
    files = [p for p in files if os.path.isfile(p) and not os.path.islink(p)]
    providers = defaultdict(set)
    for d, _, names in os.walk(ROOT):
        for x in names:
            p = os.path.join(d, x)
            if x.endswith('.so') and not os.path.islink(p) and (e := elf(p)):
                for s in e[3]:
                    providers[s, e[0]].add(os.path.relpath(p, ROOT))

    checked = problems = 0
    for p in sorted(files):
        e = elf(p)
        if not e:
            continue
        checked += 1
        wide, _, undefined, _ = e
        seen, queue, missing_libs = {p}, [p], {}
        while queue:
            q = queue.pop(0)
            for n in list(elf(q)[1]) + extra.get(q, []):
                t = find(n, wide)
                if not t:
                    missing_libs[n] = os.path.relpath(q, ROOT)
                elif t not in seen:
                    seen.add(t)
                    queue.append(t)
        have = set().union(*(elf(q)[3] for q in seen))
        lost = sorted(undefined - have)
        if not lost and not missing_libs:
            continue
        problems += 1
        print(os.path.relpath(p, ROOT))
        for n, by in missing_libs.items():
            print(f'    no library {n} (needed by {by})')
        for s in lost:
            where = sorted(providers.get((s, wide), ()))
            print(f'    no symbol {s}' + (f'   (is in {where[0]})' if where else ''))
    print(f'{checked} files checked, {problems} with problems')
    sys.exit(problems > 0)


if __name__ == '__main__':
    main()

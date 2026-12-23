#!/usr/bin/env python3
"""Show what stock libraries import from the libraries of Android itself.

usage: blob_imports.py <unpacked stock system> <lib|lib64> <library> [...]

Follows the dependencies through vendor/<lib> and lists, per library in system/<lib>, the symbols used.
"""
import functools
import os
import subprocess
import sys

stock, bits, roots = sys.argv[1], sys.argv[2], sys.argv[3:]
PLAIN = {'libc.so', 'libm.so', 'libdl.so', 'liblog.so', 'libz.so', 'libc++.so', 'libstdc++.so'}


@functools.lru_cache(None)
def elf(path):
    out = subprocess.run(['readelf', '-dW', '--dyn-syms', path], capture_output=True, text=True).stdout
    needed, defined, undefined = [], set(), set()
    for line in out.splitlines():
        if '(NEEDED)' in line:
            needed.append(line.split('[')[1].rstrip(']'))
        f = line.split()
        if len(f) >= 8 and f[0].endswith(':') and f[4] in ('GLOBAL', 'WEAK'):
            name = f[7].split('@')[0]
            if f[6] == 'UND':
                if f[4] == 'GLOBAL':
                    undefined.add(name)
            else:
                defined.add(name)
    return needed, defined, undefined


def find(name):
    for d in (f'vendor/{bits}', f'vendor/{bits}/hw', f'vendor/{bits}/egl', bits):
        p = os.path.join(stock, d, name)
        if os.path.isfile(p):
            return p


queue, seen, uses = [find(r) for r in roots], [], {}
while queue:
    p = queue.pop(0)
    if p in seen:
        continue
    seen.append(p)
    needed, _, undefined = elf(p)
    for n in needed:
        q = find(n)
        if q is None:
            print('not found:', n, 'for', os.path.basename(p))
        elif '/vendor/' in q:
            queue.append(q)
        elif n not in PLAIN:
            for s in undefined & elf(q)[1]:
                uses.setdefault(n, {}).setdefault(s, set()).add(os.path.basename(p))
print('vendor libraries:', ' '.join(os.path.basename(p) for p in seen))
names = sorted({s for u in uses.values() for s in u})
plain = dict(zip(names, subprocess.run(['c++filt'], input='\n'.join(names), capture_output=True, text=True).stdout.split('\n')))
for lib, symbols in sorted(uses.items()):
    print(f'== {lib}: {len(symbols)}')
    for s in sorted(symbols, key=plain.get):
        print('  ', plain[s], '<-', ','.join(sorted(symbols[s])))

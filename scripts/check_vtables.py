#!/usr/bin/env python3
"""Find stock libraries that rely on C++ classes whose function table changed between stock and our build.

If 7.1 adds a virtual function to a class, all functions behind it move. A stock library that uses the table of
that class, or brings a table of its own for it, then calls the wrong function. This compares the size of every
exported table in the stock system with the one in our build.

usage: check_vtables.py <unpacked stock system> <folder with stock libraries> <system folder of the build>
"""
import collections, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor


def symbols(lib):
    out = subprocess.run(['readelf', '--dyn-syms', '-W', lib], capture_output=True, text=True).stdout
    defined, needed = {}, set()
    for f in map(str.split, out.split('\n')):
        if len(f) > 7 and f[0].endswith(':'):
            name = f[7].split('@')[0]
            if f[6] == 'UND':
                needed.add(name)
            elif f[3] == 'OBJECT' and name.startswith('_ZTV'):
                defined[name] = int(f[2], 0)
    return defined, needed


def scan(root):
    libs = []
    for d, _, files in os.walk(root):
        for f in files:
            p = os.path.join(d, f)
            if not os.path.islink(p) and os.path.isfile(p):
                with open(p, 'rb') as x:
                    if x.read(4) == b'\x7fELF':
                        libs.append(p)
    with ThreadPoolExecutor(max(1, os.cpu_count() // 2)) as ex:
        return {os.path.relpath(p, root): s for p, s in zip(libs, ex.map(symbols, libs))}


stock, blobs, built = map(scan, sys.argv[1:4])
bits = lambda lib: 64 if 'lib64' in lib else 32
name = lambda n: subprocess.run(['c++filt', n], capture_output=True, text=True).stdout.strip()[len('vtable for '):]
changed = {32: {}, 64: {}}
for lib in (built.keys() & stock.keys()) - blobs.keys():
    for table, size in built[lib][0].items():
        if stock[lib][0].get(table, size) != size:
            changed[bits(lib)][table] = (stock[lib][0][table], size)
found = 0
for lib, (defined, needed) in sorted(blobs.items()):
    for table, (old, new) in sorted(changed[bits(lib)].items()):
        how = ('uses' if table in needed else 'has its own table of' if defined.get(table, new) != new else
               'derives from' if '_ZTI' + table[4:] in needed else None)
        if how:
            found += 1
            print(f'{lib} {how} {name(table)} ({old} -> {new} bytes)')
print(f'{sum(map(len, changed.values()))} tables changed, {found} uses in stock libraries')

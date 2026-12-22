#!/usr/bin/env python3
"""Find objects whose size changed between the stock libraries and our build.

A stock library that creates an object of a class from Android itself (`new Surface(...)`) has the size of
that object built in. If the class grew in 7.1, its constructor writes past the end of the memory and damages
whatever lies behind it. This compares the size reserved before each constructor call with the one that our own
libraries reserve for the same constructor. Constructors that our libraries call with several sizes belong to
base classes and members of larger objects and are left out.

usage: check_object_sizes.py <folder with stock libraries> <symbols/system folder of the build> <objdump arm> <objdump arm64>
"""
import collections, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

SMALLEST = 8  # Android's malloc never hands out less
IMM = re.compile(r'\t(?:movs?|movw|mov\.w|mov|orr)\t([wxr]\d+), (?:wzr, |xzr, )?#(0x[0-9a-f]+|\d+)')
CALL = re.compile(r'\t(?:blx?|bl)\t[0-9a-f]+ <([^>+]+)>')
MOVE = re.compile(r'\t(?:mov|movs)\t([wxr]\d+), ([wxr]\d+)$')

def sizes(lib, objdump):
    """{constructor: {size: function that does it}}"""
    out = subprocess.run([objdump, '-d', '--no-show-raw-insn', lib], capture_output=True, text=True).stdout
    found, imm, size, age, fn = collections.defaultdict(dict), {}, None, 0, ''
    for line in out.split('\n'):
        if line.endswith('>:'):
            fn, imm, size = line.split('<')[1][:-2], {}, None
            continue
        m = IMM.search(line)
        if m:
            imm[m.group(1).lstrip('wxr')] = int(m.group(2), 0)
            continue
        m = CALL.search(line)
        if not m:
            continue
        name = m.group(1).split('@')[0]
        if name in ('_Znwj', '_Znwm'):
            size, age = imm.get('0'), 0
        elif size is not None:
            age += 1
            if re.search(r'C[12]E', name):
                found[name].setdefault(size, fn)
                size = None
            elif age > 3:
                size = None
        imm.pop('0', None)
    return found

def imports(lib):
    out = subprocess.run(['readelf', '--dyn-syms', '-W', lib], capture_output=True, text=True).stdout
    return {f[7].split('@')[0] for f in map(str.split, out.split('\n')) if len(f) > 7 and f[6] == 'UND'}

def bits(lib):
    with open(lib, 'rb') as f:
        h = f.read(5)
    return {1: 32, 2: 64}.get(h[4]) if h[:4] == b'\x7fELF' else None

def scan(root, dumps, skip=()):
    libs = []
    for d, _, files in os.walk(root):
        for f in files:
            p = os.path.join(d, f)
            if not os.path.islink(p) and os.path.relpath(p, root) not in skip and bits(p):
                libs.append(p)
    with ThreadPoolExecutor(max(1, os.cpu_count() // 2)) as ex:
        return list(zip(libs, ex.map(lambda p: sizes(p, dumps[bits(p)]), libs)))

stock, built, od32, od64 = sys.argv[1:5]
dumps = {32: od32, 64: od64}
vendor = {os.path.relpath(os.path.join(d, f), stock) for d, _, fs in os.walk(stock) for f in fs}
ours = {32: collections.defaultdict(set), 64: collections.defaultdict(set)}
for lib, found in scan(built, dumps, vendor):
    for ctor, s in found.items():
        ours[bits(lib)][ctor] |= set(s)
demangle = lambda n: subprocess.run(['c++filt', n], capture_output=True, text=True).stdout.strip()
same = bad = 0
for lib, found in sorted(scan(stock, dumps)):
    needed = imports(lib)  # a class that the library brings along itself is no problem
    for ctor, s in found.items():
        if ctor not in needed:
            continue
        known = ours[bits(lib)].get(ctor)
        for size, fn in s.items():
            if not known or len(known) > 1:
                continue
            if max(size, SMALLEST) >= min(known):
                same += 1
            else:
                bad += 1
                print(f'{os.path.relpath(lib, stock)}: {demangle(ctor)}\n    stock {size} bytes, ours {min(known)}, in {demangle(fn)}')
print(f'{same} kinds of objects have enough room, {bad} do not')
sys.exit(bad > 0)

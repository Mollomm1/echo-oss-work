#!/usr/bin/env python3
"""List the constant and data tables of kernel B whose bytes are not in kernel A.

usage: compare_data.py <Image A> <Image B> <System.map B> [regex on symbol names]
Tables with kernel pointers, strings only and zeroes are skipped, so what is
left are settings: frequencies, voltages, register lists, tuning values.
"""
import re, sys
import numpy as np

A = open(sys.argv[1], "rb").read()
B = open(sys.argv[2], "rb").read()
BASE = 0xffffffc000080000
rx = re.compile(sys.argv[4]) if len(sys.argv) > 4 else None
syms = sorted((int(f[0], 16), f[1], f[2]) for f in (l.split() for l in open(sys.argv[3])) if len(f) == 3 and len(f[0]) == 16)
addrs = sorted({s[0] for s in syms})
nxt = dict(zip(addrs, addrs[1:]))
seen = set()
for a, t, n in syms:
    if t not in "dDrR" or a in seen or a not in nxt:
        continue
    seen.add(a)
    o, size = a - BASE, nxt[a] - a
    if not 12 <= size <= 1 << 17 or o + size > len(B) or (rx and not rx.search(n)):
        continue
    d = B[o:o + size].rstrip(b"\0")
    if len(d) < 8 or re.match(rb"^(__func__|__ksym|__kstr|__param|descriptor|\.LC|__UNIQUE)", n.encode()):
        continue
    w = np.frombuffer(B[o:o + (size & ~3)], "<u4")
    if ((w & 0xfffffff0) == 0xffffffc0).any() and (o % 8 == 0):
        continue
    if all(32 <= c < 127 or c in (0, 9, 10) for c in d):
        continue
    if A.find(d) < 0:
        print("%x %s %6d %s" % (a, t, size, n))

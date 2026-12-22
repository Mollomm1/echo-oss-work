#!/usr/bin/env python3
"""Compare the machine code of two kernels function by function.

usage: compare_kernels.py <Image A> <symbols A> <Image B> <symbols B> [regex]
Symbols are /proc/kallsyms or System.map. Addresses in branches, adrp and the
offsets that go with them are masked. With a regex, matching functions are
listed with their similarity; without one a summary is printed.
"""
import collections, difflib, re, struct, sys

BASE = 0xffffffc000080000


def load(image, symbols):
    data = open(image, "rb").read()
    syms = []
    for line in open(symbols):
        f = line.split()
        if len(f) >= 3 and len(f[0]) == 16 and not f[2].startswith("$"):
            syms.append((int(f[0], 16), f[1], f[2]))
    syms.sort()
    lo = next(a for a, _, n in syms if n == "_stext")
    hi = next(a for a, _, n in syms if n in ("__start_rodata", "_etext"))
    addrs = sorted({a for a, _, _ in syms})
    nxt = dict(zip(addrs, addrs[1:]))
    out = collections.defaultdict(list)
    for a, t, n in syms:
        if t not in "tTwW" or not lo <= a < hi:
            continue
        size = min(nxt.get(a, a) - a, 65536)
        ops = struct.unpack_from("<%dI" % (size // 4), data, a - BASE)
        out[re.sub(r"\.(constprop|isra|part)\.\d+$", "", n)].append([mask(o) for o in ops if o])
    return out


def mask(o):
    if o & 0x7c000000 == 0x14000000:            # b, bl
        return o & 0xfc000000
    if o & 0x1f000000 == 0x10000000:            # adr, adrp
        return o & 0x9f000000
    if o & 0xff000010 == 0x54000000 or o & 0x7e000000 in (0x34000000, 0x36000000):
        return o & 0xff00001f                   # b.cond, cbz, tbz
    if o & 0x7f800000 == 0x11000000 or o & 0x3b000000 == 0x39000000:
        return o & 0xffc00000                   # add imm, ldr/str imm
    return o


def ratio(x, y):
    if x == y:
        return 1.0
    return difflib.SequenceMatcher(None, x, y, autojunk=False).ratio() if len(x) * len(y) < 4e6 else 0.0


a, b = load(*sys.argv[1:3]), load(*sys.argv[3:5])
if len(sys.argv) > 5:
    rx = re.compile(sys.argv[5])
    for n in sorted(set(a) | set(b)):
        if rx.search(n):
            r = max((ratio(x, y) for x in a.get(n, []) for y in b.get(n, [])), default=None)
            print("%-50s %s" % (n, "only in A" if n not in b else "only in B" if n not in a else "%.2f" % r))
else:
    same = sum(1 for n in a if n in b and any(x == y for x in a[n] for y in b[n]))
    print("functions: A %d, B %d, in both %d, identical code %d" % (len(a), len(b), len(set(a) & set(b)), same))

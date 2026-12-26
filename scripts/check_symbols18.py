#!/usr/bin/env python3
"""Check whether the stock files find all their libraries and symbols in a system image of 18.1 or 20.

usage: check_symbols18.py <system directory of LineageOS> <vendor tree made by extract_blobs18.py>

The stock files live in the linker namespace "stock7": they see /vendor/lib*/stock7, /vendor/lib* and a few
libraries of the installed Android (SHARED in extract_blobs18.py), and nothing else.
"""
import os
import re
import subprocess
import sys
from functools import lru_cache

from check_symbols import ROOT, elf

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, 'extract_blobs18.py')) as f:
    SHARED = set(re.findall(r"'([^']+\.so)'", re.search(r'SHARED = \{(.*?)\}', f.read(), re.S)[1]))
if os.path.isfile(os.path.join(sys.argv[2], 'proprietary/vendor/lib/libcam.sensors.so')):
    SHARED.add('libcamera_metadata.so')  # version 20


def find(name, wide):
    lib = 'lib64' if wide else 'lib'
    if name in SHARED:
        dirs = [f'apex/com.android.runtime/{lib}/bionic', lib, f'{lib}/bootstrap']
    else:
        dirs = [f'vendor/{lib}{d}' for d in ('/stock7', '', '/egl', '/hw')]
    for d in dirs:
        p = os.path.join(ROOT, d, name)
        if os.path.isfile(p):
            return p


@lru_cache(None)
def versions(path, defined):
    """Symbols of a file with a version: those it has (all symbols then, version '' if none) or those it needs."""
    out = subprocess.run(['nm', '-D', '--with-symbol-versions', '--defined-only' if defined else '--undefined-only',
                          path], capture_output=True, text=True).stdout
    names = [line.split()[-1].replace('@@', '@').partition('@') for line in out.splitlines()]
    return {(n, v) for n, _, v in names if defined or v}


def main():
    vendor = os.path.join(sys.argv[2], 'proprietary')
    files = [os.path.relpath(os.path.join(d, x), vendor) for d, _, names in os.walk(vendor) for x in names]
    checked = problems = 0
    for rel in sorted(files):
        p = os.path.join(ROOT, rel)
        if not os.path.isfile(p):
            print(f'{rel}\n    is not in the system')
            problems += 1
            continue
        if not (e := elf(p)):
            continue
        checked += 1
        seen, queue, lost = {p}, [p], []
        while queue:
            q = queue.pop(0)
            # libraries of the installed Android find their own dependencies
            for n in () if os.path.basename(q) in SHARED and q != p else elf(q)[1]:
                t = find(n, e[0])
                if not t:
                    lost.append(f'no library {n} (needed by {os.path.basename(q)})')
                elif t not in seen:
                    seen.add(t)
                    queue.append(t)
        have = set().union(*(elf(q)[3] for q in seen))
        lost += [f'no symbol {s}' for s in sorted(e[2] - have)]
        # The linker takes a symbol of the right version, or one of a library without versions
        old = versions(p, False)
        if old:
            has = set().union(*(versions(q, True) for q in seen if q != p))
            names = {n for n, _ in has}
            lost += [f'no symbol {n} of version {v}' for n, v in sorted(old)
                     if n in names and (n, v) not in has and (n, '') not in has]
        if lost:
            problems += 1
            print(rel)
            for x in lost:
                print('    ' + x)
    print(f'{checked} stock files checked, {problems} with problems')
    sys.exit(problems > 0)


if __name__ == '__main__':
    main()

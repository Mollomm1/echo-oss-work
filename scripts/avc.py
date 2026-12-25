#!/usr/bin/env python3
"""Summarise the SELinux denials in logs: who wanted what, how often, with an example.
usage: scripts/avc.py LOG... [-d DOMAIN] [-v]     -v: every file name and command instead of a few"""
import argparse, collections, re
a = argparse.ArgumentParser(); a.add_argument('logs', nargs='+'); a.add_argument('-d'); a.add_argument('-v', action='store_true')
a = a.parse_args()
found = {}
for log in a.logs:
    for line in open(log, errors='replace'):
        m = re.search(r'avc: +denied +\{ ([^}]*)\}(.*)scontext=u:r:([^:\s]+)\S* tcontext=u:(?:object_r|r):([^:\s]+)\S* tclass=(\w+)', line)
        if not m or (a.d and m[3] != a.d):
            continue
        r = found.setdefault((m[3], m[4], m[5]), dict(n=0, perms=set(), who=collections.Counter(), what=collections.Counter(), enforced=0))
        r['n'] += 1; r['perms'] |= set(m[1].split()); r['enforced'] += 'permissive=0' in line
        f = dict(re.findall(r'(\w+)=("[^"]*"|\S+)', m[2]))
        r['who'][(f.get('comm') or f.get('service') or f.get('interface') or f.get('property') or '?').strip('"')] += 1
        what = (f.get('path') or f.get('name') or f.get('property') or f.get('interface') or f.get('service') or '').strip('"')
        if 'ioctlcmd' in f: what += ' ioctl ' + f['ioctlcmd']
        if 'capability' in f: what += ' capability ' + f['capability']
        r['what'][re.sub(r'\d{3,}', 'N', what)] += 1
for k, r in sorted(found.items()):
    top = None if a.v else 4
    print(f"{k[0]} {k[1]}:{k[2]} {{ {' '.join(sorted(r['perms']))} }}  x{r['n']}{' ENFORCED' if r['enforced'] else ''}")
    print('      by', ', '.join(w for w, _ in r['who'].most_common(top)), '| on', ', '.join(w for w, _ in r['what'].most_common(top)))

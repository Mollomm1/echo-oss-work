#!/usr/bin/env python3
"""Make the sleep controller programs (pcm_*_2.bin) for Linux 4.9 from the tables in the
GPL source of our 3.18 kernel (MT6735M part).
Usage: scripts/make_spm_programs.py <3.18 tree> <output directory>"""
import os, re, struct, sys
src, out = sys.argv[1:3]
P = os.path.join(src, 'drivers/misc/mediatek/base/power')
def vec(ev, resume, imme, pc):
    return pc << 16 | (1 if imme else 0) << 6 | (1 if resume else 0) << 5 | ev & 0x1f
for name, f, dst in (('suspend', 'spm_v1/mt_spm_sleep.c', 'pcm_suspend_2.bin'),
                     ('sodi', 'spm_v1/mt_spm_sodi.c', 'pcm_sodi_2.bin'),
                     ('dpidle', 'spm_v1/mt_spm_dpidle.c', 'pcm_deepidle_2.bin'),
                     ('vcore_dvfs', 'mt6735/mt_spm_vcore_dvfs_2.c', 'pcm_vcore_dvfs_2.bin')):
    s = open(os.path.join(P, f), encoding='latin1').read()
    if 'vcore' not in name:                         # one table per chip: take ours
        tab = s.index('static const u32 %s_binary[]' % name, [m.start() for m in re.finditer(r'#elif defined\(CONFIG_ARCH_MT6735M\)', s)
              if s.find('_binary[]', m.start(), m.start() + 400) > 0][0])
    else:
        tab = s.index('static const u32 %s_binary[]' % name)
    end = s.index('};', tab)
    code = [int(x, 16) for x in re.findall(r'0x[0-9a-fA-F]+', s[s.index('{', tab):end])]
    d = s[s.index('static struct pcm_desc', end):]; d = d[:d.index('};')]
    d = re.sub(r'/\*.*?\*/', '', d)
    num = lambda k: int(re.search(r'\.%s\s*=\s*(\d+)' % k, d).group(1))
    version = re.search(r'\.version\s*=\s*"([^"]+)"', d).group(1)
    vecs = [0] * 8
    for i, a in re.findall(r'\.vec(\d)\s*=\s*EVENT_VEC\(([^)]*)\)', d):
        vecs[int(i)] = vec(*[int(x) for x in a.split(',')])
    assert num('size') == len(code) and len(code) * 4 <= 0x1000, (name, len(code))
    b = struct.pack('<H', len(code)) + struct.pack('<%dI' % len(code), *code)
    b += struct.pack('<HBB8I', len(code), num('sess'), num('replace'), *vecs) + b'\0' * 4   # struct pcm_desc is padded
    b += version.encode() + b'\0'
    os.makedirs(out, exist_ok=True)
    open(os.path.join(out, dst), 'wb').write(b)
    print(dst, len(code), 'words', version)

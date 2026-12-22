#!/usr/bin/env python3
"""Check that a camera sensor driver of our kernel behaves like the one in the stock kernel.

usage: compare_sensor.py [--any-address] <stock Image> <stock symbols> <our Image> <our symbols> <driver> [<our driver>]

Both drivers run in an emulator with the same calls: open, every camera mode, every feature with
several arguments, close.  I2C traffic, delays, return values and all memory written must match.
This is repeated for blank and filled calibration memory and for a sensor with a wrong ID.
"""
import contextlib
import difflib
import io
import multiprocessing
import struct
import sys
from emulate import HEAP, Kernel, MASK32

DRIVERS = {  # name: (init function, address bytes, value bytes, ID registers)
    'hi843s': ('HI843S_MIPI_RAW_SensorInit', 2, 1, {0x0f17: 0x08, 0x0f16: 0x43}),
    'hi843b': ('HI843B_MIPI_RAW_SensorInit', 2, 1, {0x0f17: 0x08, 0x0f16: 0x43}),
    'sp2509': ('SP2509MIPISensorInit', 1, 1, {0x02: 0x25, 0x03: 0x09}),
}
# feature: argument sets (as unsigned long long[]); 'P' stands for a pointer to a scratch buffer
SETS = [[0], [1], [2, 0], [3, 1], [30, 0], [100, 64], [300, 1], [1500, 200], [2600, 512], [9000, 1024], [40000, 0x7ff],
        [0, 'P'], [1, 'P'], [2, 'P'], [3, 'P'], [4, 'P'], [9, 'P'], [0, 240], [0, 300], [1, 150], [1, 240], [2, 300], [3, 1200],
        [4, 240], [9, 900], [7, 300]]
WRONG_ID = 4  # sensor contents 0: blank calibration memory, 1-3: group of calibration data used


class Fake:
    """A sensor: registers keep what is written; the ID is fixed; unknown ones depend on the seed."""

    def __init__(self, abytes, dbytes, fixed, seed):
        self.a, self.d, self.fixed, self.seed, self.r = abytes, dbytes, fixed, seed, {}

    def write(self, d):
        a = int.from_bytes(d[:self.a], 'big')
        for i in range(self.a, len(d)):
            self.r[a + i - self.a] = d[i]

    def read(self, d, n):
        a = int.from_bytes(d[:self.a], 'big')
        if a == 0x0708 and self.a == 2:  # Hynix OTP window: value depends on the OTP address
            otp = self.r.get(0x070a, 0) << 8 | self.r.get(0x070b, 0)
            group = {1: 1, 2: 0x13, 3: 0x37}.get(self.seed, 0)
            return bytes([group if otp in (0x201, 0x235, 0xc5f) else (otp * 5 + self.seed) & 0xff])
        return bytes(self.fixed.get(a + i, self.r.get(a + i, (a * 7 + self.seed) & 0xff)) for i in range(n))


class Driver:
    def __init__(self, image, symbols, init, fake):
        k = self.k = Kernel(image, symbols, [], fake)
        addr = k.addr[init]
        # the driver is everything between the previous and the next driver file
        syms = sorted((int(p[0], 16), p[2]) for p in (l.split() for l in open(symbols)) if len(p) > 2)
        i = [a for a, _ in syms].index(addr)
        j = i
        while not syms[j - 1][1].endswith(('SensorInit', 'kdCISModulePowerOn', 'ov8858_otp')):
            j -= 1
        k.ranges.append((syms[j][0], syms[i + 1][0]))
        k.stubs['set_camera_module_name'] = lambda k: 0
        pp = k.alloc(8)
        k.call(init, pp)
        f = k.ptr(pp)
        self.open, self.get_info, self.get_resolution, self.feature, self.control, self.close = (k.ptr(f + 8 * n) for n in range(6))

    def run(self, fn, *args):
        self.k.uc.mem_write(HEAP, bytes(0x4000))
        r, log = self.k.call(fn, *args)
        return ['returns %d' % (r & MASK32)] + normal(log) + ['memory %x: %s' % (o, m) for o, m in chunks(bytes(self.k.uc.mem_read(HEAP, 0x4000)))]


def chunks(m):
    return [(i, m[i:i + 16].hex()) for i in range(0, len(m), 16) if any(m[i:i + 16])]


def normal(log):
    out = []
    for e in log:
        if e[0] in 'WB':
            out.append('write %02x %s' % (0 if ANY_ADDRESS else e[1], e[2]))
        elif e[0] == 'R':
            out.append('read %02x %s = %s' % (0 if ANY_ADDRESS else e[1], *e[2:]))
        elif e[0] == 'udelay':
            if out and out[-1].startswith('delay'):
                out[-1] = 'delay %d' % (int(out[-1].split()[1]) + e[1])
            else:
                out.append('delay %d' % e[1])
        elif e[0] == 'kdSetI2CSpeed':
            if not out or out[-1] != 'speed %d' % e[1]:
                out.append('speed %d' % e[1])
        elif e[0] not in ('do_gettimeofday',):
            out.append(str(e))
    return out


def calls(d):
    """Yield (description, function, arguments); scratch memory starts at HEAP."""
    p, buf, ln = HEAP, HEAP + 0x1000, HEAP + 0x2000
    yield 'open', (d.open,), {}
    for mode in (0, 1, 2, 3, 9, 5):
        yield 'mode %d' % mode, (d.control, mode, p, buf), {}
        yield 'info %d' % mode, (d.get_info, mode, p, buf), {}
        yield 'resolution', (d.get_resolution, p), {}
        for feat in range(3000, 3095):
            for args in SETS:
                yield 'mode %d feature %d %s' % (mode, feat, args), (d.feature, feat, p, ln), {p: args, ln: [32]}
    yield 'close', (d.close,), {}


def compare(a, b, verbose=6):
    bad = n = 0
    for (what, ca, ma), (_, cb, mb) in zip(calls(a), calls(b)):
        res = []
        for d, c, mem in ((a, ca, ma), (b, cb, mb)):
            u = d.k.uc
            u.mem_write(HEAP, bytes(0x4000))
            for at, words in mem.items():
                u.mem_write(at, b''.join(struct.pack('<Q', HEAP + 0x1000 if w == 'P' else w) for w in words))
            r, log = d.k.call(*c)
            crashed = any(x[0] == 'ERROR' for x in log)  # then there is no return value
            res.append(['crashes' if crashed else 'returns %d' % (r & MASK32)] + normal(log) + ['memory %x: %s' % x for x in chunks(bytes(u.mem_read(HEAP, 0x4000)))])
        n += 1
        if res[0] != res[1]:
            bad += 1
            if bad <= verbose:
                diff = [l for l in difflib.unified_diff(*res, lineterm='', n=0) if not l.startswith(('---', '+++', '@@'))]
                print('DIFFERENT (- stock, + ours):', what, *diff[:24], sep='\n    ')
    return n, bad


def one(seed):
    init, ab, db, ids = DRIVERS[ARGS[4]]
    if seed == WRONG_ID:
        ids = dict.fromkeys(ids, 0x5a)
    init2 = DRIVERS[ARGS[5]][0] if len(ARGS) > 5 else init
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        n, bad = compare(Driver(ARGS[0], ARGS[1], init, Fake(ab, db, ids, seed)),
                         Driver(ARGS[2], ARGS[3], init2, Fake(ab, db, ids, seed)), 6)
        print('%s, sensor contents %s: %d calls, %d different' % (ARGS[4], 'with wrong ID' if seed == WRONG_ID else seed, n, bad))
    return bad, out.getvalue()


ANY_ADDRESS = '--any-address' in sys.argv
ARGS = [a for a in sys.argv[1:] if not a.startswith('--')]

if __name__ == '__main__':
    with multiprocessing.Pool(5) as pool:
        res = pool.map(one, range(5))
    print(*(o for _, o in res), sep='', end='')
    sys.exit(any(b for b, _ in res))

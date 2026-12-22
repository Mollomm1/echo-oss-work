#!/usr/bin/env python3
"""Run single functions of an arm64 kernel Image on the PC and log what they do to the hardware.

Every function that is not part of the code under test is replaced by a stub that only logs its
name and arguments, so the log shows the GPIO, regulator, delay and I2C calls in order.  Running
the same function of the stock kernel and of our kernel shows whether both drive a sensor alike.
"""
import struct
import sys
from unicorn import Uc, UcError, UC_ARCH_ARM64, UC_MODE_ARM, UC_HOOK_CODE, UC_HOOK_MEM_UNMAPPED
from unicorn import arm64_const as A

BASE = 0xffffffc000080000
STACK, HEAP, STOP = 0xffffffd000000000, 0xffffffd100000000, 0xffffffd200000000
MASK32 = 0xffffffff


class Kernel:
    # plain helpers that may really run
    PURE = {'memcpy', '__memcpy', 'memset', '__memset', 'strcmp', 'strncmp', 'strlen', 'strcpy', 'strncpy', 'memcmp'}

    def __init__(self, image, symbols, ranges, sensor=None):
        """ranges: list of (start, end) addresses that may run; sensor: object with write()/read()."""
        self.sym, self.addr = {}, {}
        for line in open(symbols):
            p = line.split()
            if len(p) >= 3 and p[1] in 'tTwWdDbBrRvV':
                self.sym.setdefault(int(p[0], 16), p[2])
                self.addr.setdefault(p[2], int(p[0], 16))
        data = open(image, 'rb').read()
        u = self.uc = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
        u.ctl_set_tlb_mode(1)  # addresses are used as they are, no page tables
        u.reg_write(A.UC_ARM64_REG_CPACR_EL1, 3 << 20)
        u.mem_map(BASE & ~0xfffff, 0x2000000)
        u.mem_write(BASE, data)
        u.mem_map(STACK, 0x100000)
        u.mem_map(HEAP, 0x400000)
        u.mem_map(STOP, 0x1000)
        self.ranges, self.sensor, self.log, self.heap = ranges, sensor, [], HEAP
        self.ranges += [(self.addr[n], self.addr[n] + 0x400) for n in self.PURE if n in self.addr]
        self.stubs = {}
        u.hook_add(UC_HOOK_CODE, self._code)
        u.hook_add(UC_HOOK_MEM_UNMAPPED, self._bad)

    def _bad(self, uc, kind, address, size, value, _):
        self.log.append(('FAULT', hex(address)))
        return False

    def x(self, n):
        return self.uc.reg_read(A.UC_ARM64_REG_X0 + n)

    def _code(self, uc, pc, size, _):
        if any(a <= pc < b for a, b in self.ranges) or pc == STOP:
            return
        name = self.sym.get(pc, hex(pc))
        r = self.stubs[name](self) if name in self.stubs else self.default(name)
        uc.reg_write(A.UC_ARM64_REG_X0, (r or 0) & (2**64 - 1))
        uc.reg_write(A.UC_ARM64_REG_PC, uc.reg_read(A.UC_ARM64_REG_LR))

    def default(self, name):
        if name in ('iWriteRegI2C', 'iWriteReg', 'iReadRegI2C', 'iReadReg', 'iBurstWriteReg', 'iMultiWriteReg'):
            return self.i2c(name)
        if name in ('__const_udelay', '__udelay', '__delay'):
            n = self.x(0)
            self.log.append(('udelay', round(n / 4295) if name == '__const_udelay' else n))
        elif name == 'msleep':
            self.log.append(('msleep', self.x(0)))
        elif name == '__ll_sc___cmpxchg_case_mb_4' or 'spin_' in name or name in ('printk', '__dynamic_pr_debug', 'mutex_lock', 'mutex_unlock'):
            pass
        else:
            self.log.append((name, *[self.x(i) & MASK32 for i in range(3)]))
        return 0

    def i2c(self, name):
        uc = self.uc
        if name == 'iWriteRegI2C':
            d = bytes(uc.mem_read(self.x(0), self.x(1) & 0xffff))
            self.log.append(('W', self.x(2) & 0xffff, d.hex()))
            if self.sensor:
                self.sensor.write(d)
        elif name == 'iReadRegI2C':
            d = bytes(uc.mem_read(self.x(0), self.x(1) & 0xffff))
            n = self.x(3) & 0xffff
            v = self.sensor.read(d, n) if self.sensor else bytes(n)
            uc.mem_write(self.x(2), v)
            self.log.append(('R', self.x(4) & 0xffff, d.hex(), v.hex()))
        elif name == 'iBurstWriteReg':
            d = bytes(uc.mem_read(self.x(0), self.x(1) & 0xffff))
            self.log.append(('B', self.x(2) & 0xffff, d.hex()))
            if self.sensor:
                self.sensor.write(d)
        else:
            self.log.append((name, *[hex(self.x(i)) for i in range(5)]))
        return 0

    def alloc(self, data):
        if isinstance(data, int):
            data = bytes(data)
        a = self.heap
        self.heap += (len(data) + 63) & ~63
        self.uc.mem_write(a, data)
        return a

    def ptr(self, a):
        return struct.unpack('<Q', self.uc.mem_read(a, 8))[0]

    def call(self, fn, *args, limit=50_000_000):
        """Run a function (name or address); returns (x0, log)."""
        self.log = []
        u = self.uc
        for i in range(30):
            u.reg_write(A.UC_ARM64_REG_X0 + i, 0) if i < 29 else None
        for i, v in enumerate(args):
            u.reg_write(A.UC_ARM64_REG_X0 + i, v & (2**64 - 1))
        u.reg_write(A.UC_ARM64_REG_SP, STACK + 0xf0000)
        u.reg_write(A.UC_ARM64_REG_LR, STOP)
        start = self.addr[fn] if isinstance(fn, str) else fn
        try:
            u.emu_start(start, STOP, count=limit)
        except UcError as e:
            self.log.append(('ERROR', str(e)))
        if u.reg_read(A.UC_ARM64_REG_PC) != STOP and not (self.log and self.log[-1][0] == 'ERROR'):
            self.log.append(('ERROR', 'did not finish'))
        return self.x(0), self.log


def find_range(k_symbols, first, after):
    """Address range from symbol `first` up to symbol `after`."""
    s = {}
    for line in open(k_symbols):
        p = line.split()
        if len(p) >= 3:
            s.setdefault(p[2], int(p[0], 16))
    return s[first], s[after]

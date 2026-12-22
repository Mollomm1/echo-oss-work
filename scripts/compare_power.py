#!/usr/bin/env python3
"""Check that our kernel switches the cameras, the focus motor and the flash LED like the stock kernel.

usage: compare_power.py <stock Image> <stock symbols> <our Image> <our symbols>

Runs the functions in an emulator and compares pins, supplies, PWM settings, I2C data and delays.
"""
import difflib
import struct
import sys
from emulate import HEAP, Kernel, MASK32

CAMERAS = ['hi843smipiraw', 'hi843bmipiraw', 'sp2509mipiraw']
SUPPLY = ['VCAMA', 'VCAMD', 'VCAMIO', 'VCAMAF', 'SUB_VCAMD']


def ioc(direction, magic, nr, size):
    return direction << 30 | size << 16 | ord(magic) << 8 | nr


def merge(log):
    """One line per event, delays that follow each other added up."""
    out = []
    for e in log:
        if e[0] == 'udelay' and out and out[-1][0] == 'udelay':
            out[-1] = ('udelay', out[-1][1] + e[1])
        else:
            out.append(tuple(e) if not isinstance(e, str) else (e,))
    return [' '.join(map(str, e)) for e in out]


class Phone:
    def __init__(self, image, symbols):
        k = self.k = Kernel(image, symbols, [])
        self.names = sorted((a, n) for a, n in k.sym.items())
        self.states = {}

        def lookup(k):
            name = bytes(k.uc.mem_read(k.x(1), 32)).split(b'\0')[0].decode()
            a = k.alloc(16)
            self.states[a] = name
            return a
        k.stubs.update({
            'devm_pinctrl_get': lambda k: k.alloc(16),
            'pinctrl_lookup_state': lookup,
            'pinctrl_select_state': lambda k: k.log.append(('pin', self.states.get(k.x(1), hex(k.x(1))))),
            '_hwPowerOn': lambda k: k.log.append(('on', SUPPLY[k.x(0)], k.x(1) & MASK32)) or 1,
            '_hwPowerDown': lambda k: k.log.append(('off', SUPPLY[k.x(0)])) or 1,
            'ISP_MCLK1_EN': lambda k: k.log.append(('clock', k.x(0) & 1)),
            'pwm_set_spec_config': lambda k: k.log.append(('pwm', bytes(k.uc.mem_read(k.x(0), 56)).hex())),
            'mt_pwm_disable': lambda k: k.log.append(('pwm off', k.x(0) & MASK32, k.x(1) & 1)),
            'i2c_master_send': self.send,
            'i2c_master_recv': self.recv,
            'hrtimer_start': lambda k: k.log.append(('timer', k.x(1))),
            'hrtimer_cancel': lambda k: k.log.append(('timer off',)),
            '__copy_to_user': self.copy_to_user,
        })
        for n in ('mt_set_gpio_mode', 'mt_set_gpio_dir', 'mt_set_gpio_out'):
            k.stubs[n] = lambda k, n=n: k.log.append((n[7:], k.x(0) & 0xff, k.x(1) & MASK32))
        for n in ('hrtimer_init', 'init_timer_key', 'lockdep_init_map', '_raw_spin_lock_irq'):
            k.stubs[n] = lambda k: 0

    def send(self, k):
        n = k.x(2) & 0xffff
        addr = struct.unpack('<H', k.uc.mem_read(k.x(0) + 2, 2))[0]
        k.log.append(('i2c write %02x' % addr, bytes(k.uc.mem_read(k.x(1), n)).hex()))
        return n

    def recv(self, k):
        n = k.x(2) & 0xffff
        k.uc.mem_write(k.x(1), bytes([0x12, 0x34][:n]))
        k.log.append(('i2c read', n))
        return n

    def copy_to_user(self, k):
        k.log.append(('copy_to_user', bytes(k.uc.mem_read(k.x(1), k.x(2))).hex()))
        return 0

    def allow(self, first, last):
        """Run the code from function `first` to the end of `last` for real."""
        k = self.k
        end = min(a for a, _ in self.names if a > k.addr[last])
        k.ranges.append((min(k.addr[first], k.addr[last]), end))

    def camera(self):
        k, out = self.k, {}
        for f in ('mtkcam_gpio_init', 'mtkcam_gpio_set', '_hwPowerOnCnt', '_hwPowerDownCnt', 'kdCISModulePowerOn', 'checkPowerBeforClose',
                  'supply_on', 'supply_off', 'supply_off.part.0'):
            if f in k.addr:
                self.allow(f, f)
        pdev, mode = k.alloc(0x400), k.alloc(b'x\0')
        k.call('mtkcam_gpio_init', pdev)
        for name in CAMERAS:
            n = k.alloc(name.encode() + b'\0')
            for socket in (1, 2):
                what = '%s as %s camera' % (name, ('rear', 'front')[socket - 1])
                r, log = k.call('kdCISModulePowerOn', socket, n, 1, mode)
                out[what + ' on'] = ['returns %d' % (r & MASK32)] + merge(log)
                r, log = k.call('kdCISModulePowerOn', socket, n, 0, mode)
                out[what + ' off'] = ['returns %d' % (r & MASK32)] + merge(log)
                k.call('kdCISModulePowerOn', socket, n, 1, mode)
                out[what + ' closed without switching off'] = sorted(merge(k.call('checkPowerBeforClose', mode)[1]))
                k.call('kdCISModulePowerOn', socket, n, 1, mode)
                k.call('kdCISModulePowerOn', socket, n, 0, mode)
                out[what + ' closed after switching off'] = merge(k.call('checkPowerBeforClose', mode)[1])
        return out

    def flash(self):
        k, out = self.k, {}
        # leds_strobe.c is everything between the previous file and strobe_VDIrq
        i = [n for _, n in self.names].index('constantFlashlightInit')
        first = i
        while self.names[first - 1][1] not in ('strobeInit_main_sid2_part1',):
            first -= 1
        k.ranges.append((self.names[first][0], self.names[i + 1][0]))
        pp = k.alloc(8)
        k.call('constantFlashlightInit', pp)
        open_, release, ioctl = (k.ptr(k.ptr(pp) + 8 * i) for i in range(3))
        cmd = {n: ioc(2, 'S', v, 4) for n, v in (('timeout', 100), ('step', 105), ('duty', 110), ('onoff', 115))}

        def do(what, fn, *args):
            r, log = k.call(fn, *args)
            out['flash: ' + what] = ['returns %d' % (r & MASK32)] + merge(log)
        do('open', open_, 0)
        do('open twice', open_, 0)
        for ms in (0, 500, 1000, 2500):
            for duty in (-1, 0, 1, 2, 10):
                t = ' (%d ms, duty %d)' % (ms, duty)
                do('timeout' + t, ioctl, cmd['timeout'], ms)
                do('duty' + t, ioctl, cmd['duty'], duty)
                do('step' + t, ioctl, cmd['step'], 1)
                do('on' + t, ioctl, cmd['onoff'], 1)
                do('off' + t, ioctl, cmd['onoff'], 0)
        do('unknown request', ioctl, cmd['onoff'] + 1, 0)
        do('release', release, 0)
        do('release twice', release, 0)
        return out

    def lens(self):
        k, out = self.k, {}
        for drv, suffix in (('DW9718SAF', ''), ('DW9814AF', '_Main')):
            f = {n: next(x for x in ('%s_%s%s' % (drv, n, suffix), '%s_%s_Main' % (drv, n)) if x in k.addr)
                 for n in ('SetI2Cclient', 'Ioctl', 'Release')}
            i = [n for _, n in self.names].index(f['SetI2Cclient'])
            first = i
            while not self.names[first - 1][1].endswith('_SetI2Cclient_Main') and self.names[first - 1][1] != 'AF_PowerDown':
                first -= 1
            k.ranges.append((self.names[first][0], self.names[i + 1][0]))
            client, lock, opened, user = k.alloc(0x400), k.alloc(16), k.alloc(4), k.alloc(64)
            k.uc.mem_write(client + 2, struct.pack('<H', 0x0c))
            k.uc.mem_write(opened, struct.pack('<I', 1))
            k.call(f['SetI2Cclient'], client, lock, opened)
            steps = [('info', ioc(2, 'A', 0, 16), user)] + [('move %d' % p, ioc(1, 'A', 1, 4), p) for p in (0, 1, 100, 100, 511, 1023, 1024, 300)] + \
                [('far limit 10', ioc(1, 'A', 2, 4), 10), ('move 5', ioc(1, 'A', 1, 4), 5), ('near limit 600', ioc(1, 'A', 3, 4), 600),
                 ('move 700', ioc(1, 'A', 1, 4), 700), ('info again', ioc(2, 'A', 0, 16), user), ('unknown request', ioc(1, 'A', 9, 4), 0)]
            for i, (what, c, arg) in enumerate(steps):
                r, log = k.call(f['Ioctl'], 0, c, arg)
                out['%s: %d %s' % (drv, i, what)] = ['returns %d' % (r & MASK32)] + merge(log)
            r, log = k.call(f['Release'], 0, 0)
            out[drv + ': release'] = ['returns %d' % (r & MASK32), 'opened %s' % bytes(k.uc.mem_read(opened, 4)).hex()] + merge(log)
        return out


if __name__ == '__main__':
    bad = 0
    for part in ('camera', 'flash', 'lens'):
        a, b = (getattr(Phone(*sys.argv[i:i + 2]), part)() for i in (1, 3))
        n = 0
        for what in a:
            if '-v' in sys.argv:
                print(what, *a[what], sep='\n    ')
            if a[what] != b[what]:
                n += 1
                print('DIFFERENT (- stock, + ours):', what,
                      *[l for l in difflib.unified_diff(a[what], b[what], lineterm='', n=9)][3:], sep='\n    ')
        events = sum(len(v) - 1 for v in a.values())
        print('%s: %d calls with %d events, %d different' % (part, len(a), events, n))
        bad += n
    sys.exit(bool(bad))

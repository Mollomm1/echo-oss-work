#!/usr/bin/env python3
"""Generate panel_data.h for the V4701 LCM driver from the stock kernel.

usage: extract_panels.py <Image> <kallsyms> <panel_data.h>
Image is the uncompressed stock kernel, kallsyms comes from /proc/kallsyms on
the phone (as root, with kptr_restrict 0). Only register values and timings are
read; the driver code itself is in v4701_hd720_dsi_vdo.c.
"""
import struct, sys, re

BASE = 0xffffffc000080000
# tag, name, id register value, extra reset pulse in init
PANELS = [("hx8394f_boyi", "hx8394f_auo4p7hd_boyi_v4701"),
          ("hx8394f_guoxian", "hx8394f_auo4p7hd_guoxian_v4701"),
          ("otm1287_boyi", "otm1287_boe4p7hd_boyi_v4701"),
          ("fl11281_huayu", "fl11281_auo4p7hd_huayu_v4701")]
# offsets in LCM_PARAMS (struct is 0x400 bytes here and in the stock kernel)
F = {0: "type", 24: "width", 28: "height", 460: "dsi.mode", 480: "dsi.LANE_NUM",
     496: "dsi.data_format.format", 500: "dsi.intermediat_buffer_num", 504: "dsi.PS",
     508: "dsi.word_count", 512: "dsi.packet_size", 520: "dsi.vertical_sync_active",
     524: "dsi.vertical_backporch", 528: "dsi.vertical_frontporch",
     536: "dsi.vertical_active_line", 540: "dsi.horizontal_sync_active",
     544: "dsi.horizontal_backporch", 548: "dsi.horizontal_frontporch",
     556: "dsi.horizontal_active_pixel", 656: "dsi.PLL_CLOCK", 672: "dsi.ssc_disable",
     684: "dsi.cont_clock", 808: "dsi.customization_esd_check_enable",
     812: "dsi.esd_check_enable", 832: "dsi.noncont_clock",
     836: "dsi.noncont_clock_period", 996: "physical_width", 1000: "physical_height"}
for i in range(3):
    o = 844 + 12 * i
    F[o] = f"dsi.lcm_esd_check_table[{i}].cmd"
    F[o + 1] = f"dsi.lcm_esd_check_table[{i}].count"
    for j in range(10):
        F[o + 2 + j] = f"dsi.lcm_esd_check_table[{i}].para_list[{j}]"

img = open(sys.argv[1], "rb").read()
syms = sorted((int(l.split()[0], 16), l.split()[2]) for l in open(sys.argv[2]) if len(l.split()) >= 3)
addrs = [a for a, _ in syms]
u32 = lambda va: struct.unpack_from("<I", img, va - BASE)[0]
u64 = lambda va: struct.unpack_from("<Q", img, va - BASE)[0]
end = lambda va: next(a for a in addrs if a > va)


def find_driver(name):
    s = img.index(b"\0" + name.encode() + b"\0") + 1 + BASE
    # a match is only valid if get_params/init pointers follow the name
    i = -8
    while True:
        i = img.index(struct.pack("<Q", s), i + 8)
        if u64(BASE + i + 24) >> 32 == 0xffffffc0:
            return BASE + i


def run_get_params(va):
    """Interpret the straight-line mov/str code of lcm_get_params."""
    w, out = {31: 0}, {}
    for pc in range(va, end(va), 4):
        op = u32(pc)
        rd, rn = op & 31, op >> 5 & 31
        if op & 0x7f800000 == 0x52800000:                      # movz
            w[rd] = (op >> 5 & 0xffff) << (16 * (op >> 21 & 3))
        elif op & 0x7f800000 == 0x12800000:                    # movn
            w[rd] = ~((op >> 5 & 0xffff) << (16 * (op >> 21 & 3))) & 0xffffffff
        elif op & 0xffc00000 == 0xb9000000 and rn == 19:       # str w, [x19,#]
            out[(op >> 10 & 0xfff) * 4] = w[rd]
        elif op & 0xffc00000 == 0x39000000 and rn == 19:       # strb w, [x19,#]
            out[op >> 10 & 0xfff] = w[rd] & 0xff
        elif op & 0x7fe0ffe0 == 0x2a0003e0:                    # mov reg
            w[rd] = w.get(op >> 16 & 31)
        elif op & 0xffc0001f in (0xf9000013, 0xf9400013) or op & 0xfc000000 == 0x94000000 \
                or op & 0x7fc00000 in (0x29000000, 0x29800000, 0x28800000, 0x29400000, 0x28c00000) \
                or op in (0xd65f03c0, 0x910003fd):
            pass                                               # prologue, memset, epilogue
        elif op & 0xffe0ffe0 == 0xaa0003e0:
            pass
        else:
            sys.exit("get_params: unknown instruction %08x at %x" % (op, pc))
    return out


def table_call(va):
    """(address, count) handed to push_table in lcm_init / lcm_suspend."""
    x, cnt = {}, None
    for pc in range(va, end(va), 4):
        op = u32(pc)
        rd, rn = op & 31, op >> 5 & 31
        if op & 0x9f000000 == 0x90000000:                      # adrp
            imm = (op >> 5 & 0x7ffff) << 2 | op >> 29 & 3
            imm -= (imm & 1 << 20) << 1
            x[rd] = (pc & ~0xfff) + (imm << 12)
        elif op & 0xffc00000 == 0x91000000 and rn in x:        # add imm
            x[rd] = x[rn] + (op >> 10 & 0xfff)
        elif op & 0xffe0001f == 0x52800001:                    # mov w1,#
            cnt = op >> 5 & 0xffff
        elif op & 0xfc000000 == 0x94000000:                    # bl
            off = (op & 0x3ffffff) - ((op & 0x2000000) << 1)
            if dict(syms).get(pc + 4 * off, "").startswith("push_table"):
                return x[0], cnt
    sys.exit("no push_table call in %x" % va)


def compare_value(va):
    for pc in range(va, end(va), 4):
        op = u32(pc)
        if op & 0xffc0001f == 0x7100001f:                      # cmp w,#imm
            return op >> 10 & 0xfff
    sys.exit("no id compare")


def table(va, n):
    rows = []
    for i in range(n):
        cmd, cnt = struct.unpack_from("<IB", img, va - BASE + 72 * i)
        para = img[va - BASE + 72 * i + 5:][:64]
        if cmd == 0xfffe:
            rows.append("\t{REGFLAG_DELAY, %d, {} }," % cnt)
        elif cmd == 0xffff:
            rows.append("\t{REGFLAG_END_OF_TABLE, 0, {} },")
        else:
            if cnt > 64 or any(para[max(cnt, 1):]):
                print("note: 0x%02X uses %d bytes, more are set" % (cmd, cnt))
            h = ["0x%02X" % b for b in para[:max(cnt, 1)]]
            ls = [", ".join(h[k:k + 10]) for k in range(0, len(h), 10)]
            rows.append("\t{0x%02X, %d, {%s} }," % (cmd, cnt, ",\n\t\t".join(ls)))
    return "\n".join(rows)


o = ["/*", " * Panel data of the ECHO Moon (V4701_FR1), generated by extract_panels.py", " * from the stock 3.18.35 kernel. Do not edit.", " */", ""]
for tag, name in PANELS:
    d = find_driver(name)
    get, init, susp, cmp_ = u64(d + 16), u64(d + 24), u64(d + 32), u64(d + 80)
    p, (it, ic), (st, sc) = run_get_params(get), table_call(init), table_call(susp)
    bad = [k for k in p if k not in F]
    if bad:
        sys.exit("%s: unmapped offsets %s" % (name, bad))
    print(name, "id 0x%02x" % compare_value(cmp_), "init", ic, "suspend", sc, "params", len(p))
    o += ["#define %s_ID 0x%02X" % (tag, compare_value(cmp_)), "",
          "static struct LCM_setting_table %s_init[] = {" % tag, table(it, ic), "};", "",
          "static struct LCM_setting_table %s_sleep[] = {" % tag, table(st, sc), "};", "",
          "static void %s_params(LCM_PARAMS *params)" % tag, "{", "\tmemset(params, 0, sizeof(*params));"]
    o += ["\tparams->%s = %s;" % (F[k], v if k < 844 or k >= 996 else hex(v)) for k, v in sorted(p.items())]
    o += ["}", ""]
open(sys.argv[3], "w").write("\n".join(o))

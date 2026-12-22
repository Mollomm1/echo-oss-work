#!/usr/bin/env python3
"""Replace the battery curves in mt_battery_meter_table.h with the ones of the
stock ECHO Moon kernel.

usage: extract_battery.py <stock Image> <mt_battery_meter_table.h>
"""
import re, struct, sys

ROWS = 66
# offsets in the uncompressed stock 3.18.35 image (build ECHO_v009_170412)
PROFILE = 0xe3d848      # -10, 0, 25, 50 C, {depth of discharge %, mV}
R_PROFILE = 0xe3e088    # same temperatures, {mOhm, mV}
TITLES = ["T0 -10C", "T1 0C", "T2 25C", "T3 50C"]

img = open(sys.argv[1], "rb").read()
path = sys.argv[2]
text = open(path).read()


def table(base, i):
    raw = struct.unpack_from("<%di" % (2 * ROWS), img, base + i * ROWS * 8)
    return list(zip(raw[::2], raw[1::2]))


for i in range(4):
    p, r = table(PROFILE, i), table(R_PROFILE, i)
    assert p[0][0] == 0 and p[-1][0] == 100, "profile %d: %s" % (i, p)
    # the vendor data has one 5 mV step up at 99 %, and hand-edited 100 % points
    assert all(a[0] <= b[0] and a[1] + 5 >= b[1] for a, b in zip(p, p[1:])), "profile %d not monotonic" % i
    assert all(a[1] == b[1] or a[0] == 100 for a, b in zip(p, r)), "profile %d: voltages differ from r_profile" % i
    for kind, name, data in (("BATTERY", "battery_profile_t%d" % i, p), ("R", "r_profile_t%d" % i, r)):
        body = "%s_PROFILE_STRUCT %s[] = {\n" % (kind, name) + "".join("\t{%d, %d},\n" % x for x in data) + "};"
        text, n = re.subn(r"%s_PROFILE_STRUCT %s\[\] = \{.*?\n\};" % (kind, name), lambda m: body, text, flags=re.S)
        assert n == 1, name
for kind, name in (("BATTERY", "battery_profile_temperature"), ("R", "r_profile_temperature")):
    text, n = re.subn(r"%s_PROFILE_STRUCT %s\[\] = \{.*?\n\};" % (kind, name),
                      "%s_PROFILE_STRUCT %s[%d];" % (kind, name, ROWS), text, flags=re.S)
    assert n == 1, name
open(path, "w").write(text)
print("wrote 4 curves of %d points" % ROWS)

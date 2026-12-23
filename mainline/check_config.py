#!/usr/bin/env python3
"""Report wanted kernel options that did not get their value.

usage: check_config.py <wanted options> <.config>
"""
import re, sys


def read(path):
    r = {}
    for l in open(path):
        if m := re.match(r"(CONFIG_\w+)=(.*)", l):
            r[m[1]] = m[2]
        elif m := re.match(r"# (CONFIG_\w+) is not set", l):
            r[m[1]] = "n"
    return r


have = read(sys.argv[2])
for k, v in read(sys.argv[1]).items():
    if have.get(k, "n") != v:
        print("config: %s is %s, wanted %s" % (k, have.get(k, "n"), v))

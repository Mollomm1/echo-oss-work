#!/usr/bin/env python3
"""Copy the live kernel log of the test system (cat /dev/kmsg on port 9001) to a file.

usage: klog.py <file> <seconds>
"""
import re, socket, sys, time

end = time.time() + float(sys.argv[2])
rest = b""
with open(sys.argv[1], "w") as f, socket.create_connection(("172.16.42.1", 9001), 5) as s:
    s.settimeout(0.5)
    while time.time() < end:
        try:
            d = s.recv(65536)
        except socket.timeout:
            continue
        except OSError:
            break
        if not d:
            break
        *lines, rest = (rest + d).split(b"\n")
        for line in lines:
            if m := re.match(rb"\d+,\d+,(\d+),[^;]*;(.*)", line):
                f.write("[%12.6f] %s\n" % (int(m[1]) / 1e6, m[2].decode("utf-8", "replace")))
        f.flush()

#!/usr/bin/env python3
"""Copy a file into the mainline test system (over the USB network) and check it.

usage: push.py <file> <path on the phone>
"""
import hashlib, os, socket, subprocess, sys, time

src, dst = sys.argv[1:]
data = open(src, "rb").read()
run = [sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "run.py")]
subprocess.run(run + ["rm -f %s.ok; (nc -l -p 9000 > %s; touch %s.ok) </dev/null >/dev/null 2>&1 & sleep 0.3" % (dst, dst, dst)], check=True)
t = time.time()
with socket.create_connection(("172.16.42.1", 9000), 5) as s:
    s.sendall(data)
    s.shutdown(socket.SHUT_WR)
    while s.recv(4096):
        pass
out = subprocess.run(run + ["-t", "60", "n=0; until [ -e %s.ok ] || [ $n -gt 50 ]; do sleep 0.1; n=$((n+1)); done; rm -f %s.ok; md5sum < %s" % (dst, dst, dst)],
                     check=True, capture_output=True, text=True).stdout
if hashlib.md5(data).hexdigest() not in out:
    sys.exit("%s: the copy is damaged: %s" % (dst, out.strip()))
print("%s: %d bytes in %.1f s, checked" % (dst, len(data), time.time() - t))

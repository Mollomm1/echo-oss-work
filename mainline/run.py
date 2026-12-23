#!/usr/bin/env python3
"""Run a shell command on the mainline test system, over the USB network or else its serial port.

usage: run.py [-s] [-t seconds] <command>     -s: serial port only
"""
import os, re, select, socket, sys, termios, time, tty

args, timeout, serial_only = sys.argv[1:], 20.0, False
if args and args[0] == "-s":
    serial_only, args = True, args[1:]
if args and args[0] == "-t":
    timeout, args = float(args[1]), args[2:]
end = time.time() + timeout
tag = "end%d" % os.getpid()
# the end mark is split so that an echo of the command does not match it
text = ("\n%s\necho \"=%s\"\"=$?=\"\n" % (" ".join(args), tag)).encode()


def net():
    s = socket.create_connection(("172.16.42.1", 2323), 2)
    s.sendall(text + b"exit\n")
    s.setblocking(False)
    return s.fileno(), s


def serial():
    base = "/dev/serial/by-id/"
    dev = next(base + n for n in os.listdir(base) if "Moon_mainline" in n)
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    tty.setraw(fd)
    termios.tcflush(fd, termios.TCIOFLUSH)
    os.write(fd, b"stty -echo 2>/dev/null\n" + text)
    return fd, None


fd = None
while fd is None:
    for way in ((serial,) if serial_only else (net, serial)):
        try:
            fd, keep = way()
            break
        except (OSError, StopIteration) as e:
            err = e
    else:
        if time.time() > end:
            sys.exit("no connection: %s" % err)
        time.sleep(0.5)
buf, pat = b"", re.compile(rb"=" + tag.encode() + rb"=(\d+)=")
while time.time() < end:
    if select.select([fd], [], [], 0.5)[0]:
        try:
            d = os.read(fd, 65536)
        except BlockingIOError:
            continue
        except OSError:
            break
        if not d:
            break
        buf += d
        if m := pat.search(buf):
            sys.stdout.write(buf[:m.start()].decode("utf-8", "replace").replace("\r", ""))
            sys.exit(int(m[1]))
sys.stdout.write(buf.decode("utf-8", "replace"))
sys.exit("connection closed or no answer after %g s" % timeout)

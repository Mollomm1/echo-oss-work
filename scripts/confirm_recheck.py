#!/usr/bin/env python3
"""Settle the differences left by `dump_stock.py recheck`.

If Android booted between the two reads, cache and userdata legitimately
differ. Blocks equal in both reads are confirmed. This reads every differing
1 MB block a third time and compares it with the second read, then makes the
second read the main copy. Run it in the same download-mode session as
"recheck" (no reboot in between).
"""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from dump_stock import MTK, OUT, ROOT, jobs, missing

MB = 1 << 20
todo = jobs("recheck")
if missing(todo):
    sys.exit("recheck is not complete")

ranges = []  # [new file, position in it, flash offset, length]
for new, off, size, _ in todo:
    old = OUT / new.relative_to(OUT / ".verify")
    with open(new, "rb") as a, open(old, "rb") as b:
        for pos in range(0, size, MB):
            if a.read(MB) != b.read(MB):
                n = min(MB, size - pos)
                if ranges and ranges[-1][0] == new and ranges[-1][1] + ranges[-1][3] == pos:
                    ranges[-1][3] += n
                else:
                    ranges.append([new, pos, off + pos, n])
print(f"{sum(r[3] for r in ranges) / 1e6:.0f} MB differ in {len(ranges)} ranges", flush=True)
if "--dry-run" in sys.argv:
    sys.exit()

with tempfile.TemporaryDirectory(dir=OUT) as tmp:
    script = Path(tmp, "script.txt")
    script.write_text("".join(f"ro {off:#x} {n:#x} {tmp}/{i}.bin --parttype user\n"
                              for i, (_, _, off, n) in enumerate(ranges)))
    with open(OUT / "confirm.log", "w") as log:
        subprocess.run([ROOT / "tools/venv/bin/python", "mtk.py", "script", script],
                       cwd=MTK, stdout=log, stderr=subprocess.STDOUT)
    bad = []
    for i, (new, pos, off, n) in enumerate(ranges):
        third = Path(tmp, f"{i}.bin")
        with open(new, "rb") as f:
            f.seek(pos)
            if not third.exists() or third.read_bytes() != f.read(n):
                bad.append(f"{new.name}@{pos:#x} (flash {off:#x}, {n:#x} bytes)")
if bad:
    sys.exit("NOT CONFIRMED:\n  " + "\n  ".join(bad))
for new, *_ in todo:
    os.replace(new, OUT / new.relative_to(OUT / ".verify"))
print("all differences confirmed; the second read is now the main copy")

#!/usr/bin/env python3
"""Resumable, read-only eMMC backup of the ECHO Moon (V4701_FR1, MT6737M).

Usage: dump_stock.py [--dry-run] critical|verify|system|userdata|recheck

  critical  preloader (boot0/boot1), GPT areas and every small partition
  verify    second independent read of "critical", compared by SHA-256
  system    system + cache
  userdata  userdata (encrypted with a key held by this phone's TEE)
  recheck   second read of cache, userdata and the end of system, compared
            by SHA-256 (the rest of system is covered by its verity hashes)

mtkclient silently ignores the checksum sent with every 1 MB block: apply
patches/mtkclient-enforce-read-checksum.patch first.

Pieces already on disk with the right size are skipped, so after a USB drop
just run the same stage again. Only mtkclient "ro" (read offset) commands are
issued: nothing is written to the phone.
"""
import hashlib
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "backup/stock"
MTK = ROOT / "tools/mtkclient"
BIG = ("system", "cache", "userdata")
CHUNK = 256 << 20
FLASH_SIZE = 0x3AB800000  # m_emmc_ua_size reported by the DA


def partitions():
    """[(name, offset, length)] from the primary GPT saved in gpt.bin."""
    gpt = (OUT / "gpt.bin").read_bytes()
    assert gpt[512:520] == b"EFI PART", "bad GPT"
    lba, count, size = struct.unpack_from("<QII", gpt, 512 + 72)
    parts = []
    for i in range(count):
        entry = gpt[lba * 512 + i * size:][:size]
        if len(entry) == size and any(entry[:16]):
            first, last = struct.unpack_from("<QQ", entry, 32)
            name = entry[56:128].decode("utf-16le").rstrip("\0")
            parts.append((name, first * 512, (last - first + 1) * 512))
    return parts


def jobs(stage):
    """[(file, offset, length, parttype)] for a stage."""
    parts = partitions()
    if stage in ("critical", "verify"):
        out = OUT / ".verify" if stage == "verify" else OUT
        end = max(o + n for _, o, n in parts)
        return [(out / "emmc_boot0.bin", 0, 4 << 20, "boot1"),
                (out / "emmc_boot1.bin", 0, 4 << 20, "boot2"),
                (out / "flash_head.bin", 0, min(o for _, o, _ in parts), "user"),
                (out / "flash_tail.bin", end, FLASH_SIZE - end, "user"),
                ] + [(out / f"{n}.bin", o, s, "user") for n, o, s in parts if n not in BIG]
    if stage == "recheck":
        return [(OUT / ".verify" / path.parent.name / path.name, off, size, kind)
                for path, off, size, kind in jobs("system") + jobs("userdata")
                if path.parent.name != "system.parts" or path.name == "012.bin"]
    wanted = ("system", "cache") if stage == "system" else ("userdata",)
    return [(OUT / f"{name}.parts" / f"{pos // CHUNK:03}.bin", off + pos, min(CHUNK, size - pos), "user")
            for name, off, size in parts if name in wanted for pos in range(0, size, CHUNK)]


def missing(todo):
    return [j for j in todo if not j[0].exists() or j[0].stat().st_size != j[2]]


def in_android():
    return subprocess.run(["lsusb", "-d", "0e8d:201d"], stdout=subprocess.DEVNULL).returncode == 0


def sha256(path):
    with open(path, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def main():
    args = [a for a in sys.argv[1:] if a != "--dry-run"]
    if len(args) != 1 or args[0] not in ("critical", "verify", "system", "userdata", "recheck"):
        sys.exit(__doc__)
    stage = args[0]
    todo = jobs(stage)
    left = missing(todo)
    print(f"{stage}: {len(todo) - len(left)}/{len(todo)} pieces done, "
          f"{sum(j[2] for j in left) / 1e6:.0f} MB to read", flush=True)
    if "--dry-run" in sys.argv:
        for path, off, size, kind in left:
            print(f"  {path.relative_to(ROOT)} {off:#x}+{size:#x} {kind}")
        return
    if left:
        for path, *_ in left:
            path.parent.mkdir(parents=True, exist_ok=True)
        # Android enumerates as 0e8d:201d, which mtkclient mistakes for a
        # preloader and burns its retries on: start it once Android has left
        # the bus. The preloader shows up ~2 s later, for about 1 s.
        if in_android():
            subprocess.run(["adb", "reboot"], check=True)
            while in_android():
                time.sleep(0.1)
        with tempfile.NamedTemporaryFile("w", suffix=".txt") as script, \
                open(OUT / f"{stage}.log", "a") as log:
            script.writelines(f"ro {off:#x} {size:#x} {path} --parttype {kind}\n"
                              for path, off, size, kind in left)
            script.flush()
            subprocess.run([ROOT / "tools/venv/bin/python", "mtk.py", "script", script.name],
                           cwd=MTK, stdout=log, stderr=subprocess.STDOUT)
        # mtkclient's exit code is 0 even if it never connected: check sizes
        left = missing(todo)
        if left:
            sys.exit(f"INCOMPLETE: {len(left)} pieces missing, first: {left[0][0].name}. Run again to resume.")
    if stage in ("verify", "recheck"):
        names = [p.relative_to(OUT / ".verify") for p, *_ in todo]
        bad = [str(n) for n in names if sha256(OUT / ".verify" / n) != sha256(OUT / n)]
        if bad:
            sys.exit(f"MISMATCH between the two reads: {', '.join(bad)}")
    print(f"{stage}: complete")


if __name__ == "__main__":
    main()

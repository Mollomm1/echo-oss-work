#!/usr/bin/env python3
"""Join the backup/stock/<name>.parts chunks into <name>.bin.

Uses copy_file_range, so on btrfs/xfs the result shares its extents with the
chunks and takes no extra space. Every image is compared with its chunks.
"""
import os
import sys

from dump_stock import OUT, partitions

for name, _, size in partitions():
    parts = sorted((OUT / f"{name}.parts").glob("*.bin"))
    if not parts:
        continue
    image = OUT / f"{name}.bin"
    with open(image, "wb") as out:
        for part in parts:
            with open(part, "rb") as src:
                left = os.fstat(src.fileno()).st_size
                while left:
                    left -= os.copy_file_range(src.fileno(), out.fileno(), left)
    if image.stat().st_size != size:
        sys.exit(f"{image} is {image.stat().st_size} bytes, expected {size}")
    with open(image, "rb") as whole:
        for part in parts:
            with open(part, "rb") as src:
                while block := src.read(8 << 20):
                    if whole.read(len(block)) != block:
                        sys.exit(f"{image} differs from {part}")
    print(f"{name}.bin: {size} bytes, matches its {len(parts)} chunks", flush=True)

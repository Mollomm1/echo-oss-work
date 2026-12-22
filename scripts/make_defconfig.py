#!/usr/bin/env python3
"""Build V4701_FR1_defconfig from F509_defconfig plus device/echo/V4701_FR1/kernel.config."""
import os, re
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cfg = root + "/kernel-src/nougat-mt6737m/arch/arm64/configs/"
key = lambda l: (re.match(r"(?:# )?(CONFIG_\w+)(?:=| is not set)", l) or [None, None])[1]
extra = [l for l in open(root + "/device/echo/V4701_FR1/kernel.config").read().splitlines() if key(l)]
over = {key(l) for l in extra}
base = [l for l in open(cfg + "F509_defconfig").read().splitlines() if key(l) not in over]
open(cfg + "V4701_FR1_defconfig", "w").write("\n".join(base + extra) + "\n")

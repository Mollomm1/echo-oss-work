#!/bin/bash
# Build the kernel, put it in the TWRP image without /data access, boot it from memory.
# usage: [BASE=<boot image to take the ramdisk from>] scripts/build_test.sh <name for the logs>
cd "$(dirname "$0")/.." && scripts/kmake.sh kernel -k Image.gz-dtb > out/kernel.log 2>&1 || { grep -nE 'error|undefined|Error ' out/kernel.log | head -20; exit 1; }
python3 scripts/swap_kernel.py "${BASE:-out/twrp-V4701_FR1-nocrypto.img}" out/kernel/arch/arm64/boot/Image.gz-dtb out/test-twrp-osskernel.img oss-kernel &&
exec scripts/test_boot.sh out/test-twrp-osskernel.img "$1"

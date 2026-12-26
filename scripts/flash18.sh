#!/bin/bash
# Write a LineageOS 18.1 (or 20: LOS=20) test build to the system partition and start its boot image from memory.
# usage: scripts/flash18.sh <name for the logs> [seconds to wait for Android]
#        BOOT=image   another boot image, for example from boot18_debug.py
R=$(cd "$(dirname "$0")/.." && pwd); P=$R/out/lineage${LOS:-18}/target/product/V4701_FR1
grep -qs '^ro.audio.silent=1' "$P/system/vendor/build.prop" "$P/system/product/etc/build.prop" || { echo "not a silent test build, stopping"; exit 1; }
[ -n "$(adb devices | sed -n 2p)" ] && adb reboot bootloader
for _ in $(seq 60); do fastboot devices | grep -q . && break; sleep 1; done
fastboot flash system "$P/system.img" 2>&1 | tail -1 || exit 1
exec "$R/scripts/boot18.sh" "${BOOT:-$P/boot.img}" "$@"

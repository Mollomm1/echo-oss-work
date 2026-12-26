#!/bin/bash
# Replace files of a running LineageOS 18.1 (or 20: LOS=20) test build without a new installation.
# usage: scripts/push18.sh <path below system/> ...     then restart the services concerned
R=$(cd "$(dirname "$0")/.." && pwd); P=$R/out/lineage${LOS:-18}/target/product/V4701_FR1/system
adb shell mount -o rw,remount / || exit 1
for f; do adb push "$P/$f" "/system/$f" | tail -1; adb shell chmod "$(stat -c %a "$P/$f")" "/system/$f"; done
adb shell 'sync; mount -o ro,remount /'

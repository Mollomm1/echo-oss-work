#!/bin/bash
# Install Mobian on an ECHO Moon (V4701_FR1), and only on this phone.
# This DELETES the system on it and all its data (the partitions userdata and
# system). The recovery (TWRP) stays and is the way back.
#
# usage: ./install.sh --delete-everything
#
# Start TWRP on the phone, charge it to 30 % and connect USB. Needs Linux with
# adb. Takes about 10 minutes.
set -eo pipefail
D=$(cd "$(dirname "$0")" && pwd)
[ "$1" = --delete-everything ] || { sed -n '2,/^set -e/s/^# \{0,1\}//p' "$0"; exit 2; }
die() { echo "$*" >&2; exit 1; }
command -v adb >/dev/null || die "adb is missing"
[ "$(adb get-state 2>/dev/null)" = recovery ] || die "the phone is not in TWRP, or not connected"
sh_() { adb shell "$1" </dev/null | tr -d '\r'; }
model=$(sh_ 'getprop ro.product.device'); [ "$model" = V4701_FR1 ] || die "this is no ECHO Moon but \"$model\""
part() { [ "$(sh_ "grep -c '^PARTNAME=$2\$' /sys/block/mmcblk0/mmcblk0p$1/uevent")" = 1 ] || die "partition $1 is not \"$2\""; }
part 6 para; part 7 boot; part 21 system; part 23 userdata
battery=$(sh_ 'cat /sys/class/power_supply/battery/capacity')
[ "$battery" -ge 30 ] || die "the battery is at $battery %: charge it to 30 % first"
sh_ 'umount /system 2>/dev/null; umount /system_root 2>/dev/null; sync'
[ "$(sh_ "grep -c mmcblk0p21 /proc/mounts")" = 0 ] || die "the partition system is in use: restart TWRP and try again"
echo "== checking the files"
(cd "$D" && md5sum -c --quiet MD5SUMS) || die "a file is damaged: unpack the archive again"

# 1. the system
"$D/flash-twrp.sh" --delete-android "$D/mobian.img"
# 2. An old file system in "system" would be mounted by TWRP and damage the new one.
sh_ 'dd if=/dev/zero of=/dev/block/mmcblk0p21 bs=1M count=16 conv=notrunc 2>/dev/null && sync' || die "could not empty the partition system"
# 3. The boot menu of the phone leaves an order here to start TWRP every time.
sh_ 'dd if=/dev/zero of=/dev/block/mmcblk0p6 bs=1088 count=1 conv=notrunc 2>/dev/null && sync' || die "could not clear the order to start TWRP"
# 4. the kernel
size=$(stat -c %s "$D/boot.img"); sum=$(md5sum < "$D/boot.img" | cut -c1-32)
adb push "$D/boot.img" /tmp/boot.img </dev/null >/dev/null
sh_ 'dd if=/tmp/boot.img of=/dev/block/mmcblk0p7 bs=1M conv=notrunc 2>/dev/null; sync; echo 3 > /proc/sys/vm/drop_caches'
[ "$(sh_ "dd if=/dev/block/mmcblk0p7 bs=2048 count=$((size / 2048)) 2>/dev/null | md5sum" | cut -c1-32)" = "$sum" ] || die "writing the kernel failed: do not restart the phone, try again"
echo "== installed. The phone restarts; the first start takes about half a minute."
echo "   The PIN is 1234. Change it in the terminal of the phone: sudo passwd mobian"
adb reboot </dev/null

#!/bin/bash
# Install Mobian on the phone. This DELETES the Android system on it and all its
# data (partitions userdata and system). Recovery (TWRP) and all others stay.
#
# usage: mainline/install.sh --delete-android [image [--written]]
#   image: default out/mobian/mobian.img, made by mobian-image.sh
#   --written: flash-twrp.sh already wrote it
#
# The phone must run TWRP and have at least 10 % battery.
#
# 1. writes the image to "userdata" (flash-twrp.sh) and empties "system"
# 2. starts the new boot image from memory and checks the system over USB
# 3. only if that works, writes the boot image to "boot"
# To go back to Android: TWRP, "Format Data", install the LineageOS zip.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
[ "$1" = --delete-android ] || { sed -n '2,/^set -e/s/^# \{0,1\}//p' "$0"; exit 2; }
img=$(realpath "${2:-$R/out/mobian/mobian.img}"); boot=$R/out/mainline-boot.img
[ -s "$img" ] && [ -s "$boot" ] || { echo "image or boot image missing"; exit 1; }
if pgrep -f "qemu-nbd.*mobian" >/dev/null; then echo "Mobian still runs from this computer (qemu-nbd)"; exit 1; fi
wait_for() { for _ in $(seq "$1"); do eval "$2" && return 0; sleep 1; done; return 1; }
[ "$(adb get-state 2>/dev/null)" = recovery ] || { echo "the phone is not in TWRP"; exit 1; }
battery=$(adb shell cat /sys/class/power_supply/battery/capacity | tr -d '\r')
[ "$battery" -ge 10 ] || { echo "battery at $battery %: charge it to 10 % first"; exit 1; }

[ "$3" = --written ] || "$R/mainline/flash-twrp.sh" --delete-android "$img"
# An old file system there would be mounted by TWRP and damage the new one.
adb shell 'grep -q PARTNAME=system /sys/block/mmcblk0/mmcblk0p21/uevent && ! grep -qE "/system |mmcblk0p21" /proc/mounts && dd if=/dev/zero of=/dev/block/mmcblk0p21 bs=1M count=16 2>/dev/null && sync'
# The boot menu of the phone leaves an order here to start TWRP every time.
adb shell 'grep -q PARTNAME=para /sys/block/mmcblk0/mmcblk0p6/uevent && dd if=/dev/zero of=/dev/block/mmcblk0p6 bs=1088 count=1 conv=notrunc 2>/dev/null && sync'
adb reboot bootloader
wait_for 60 'fastboot devices | grep -q .' || { echo "no phone in fastboot mode"; exit 1; }
p=$(fastboot getvar product 2>&1 | sed -n 's/^product: *//p'); echo "phone: $p"
case "$p" in *6735*|*6737*|*V4701*|*v4701*) ;; *) echo "not an ECHO Moon"; exit 1 ;; esac
echo "== starting it from memory"
fastboot boot "$boot"
ok() { "$R/mainline/mssh" true 2>/dev/null; }
wait_for 180 ok || { echo "The system did not answer over USB. The boot partition was not changed."; exit 1; }
"$R/mainline/mssh" 'findmnt -no SOURCE,SIZE,USED /; systemctl is-system-running --wait; systemctl --failed --no-legend; cut -d" " -f1 /proc/uptime'
"$R/mainline/mssh" 'findmnt -no SOURCE / | grep -q "^/dev/\(mapper\|dm\)"' || { echo "not started from the internal storage"; exit 1; }
echo "== writing the boot partition"
"$R/mainline/mssh" 'sudo systemctl reboot --reboot-argument=bootloader' || true
wait_for 90 'fastboot devices | grep -q .' || { echo "the phone did not come back to fastboot"; exit 1; }
fastboot flash boot "$boot"
fastboot reboot
wait_for 60 ok || { echo "no answer after the restart"; exit 1; }
# longer than the 30 seconds after which Linux switches unused supplies off
"$R/mainline/mssh" 'sleep $((45 - $(cut -d. -f1 /proc/uptime))) 2>/dev/null; systemctl is-system-running'
echo "== installed: Mobian starts from the phone"

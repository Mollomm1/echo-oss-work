#!/bin/bash
# Write the Mobian image to "userdata" while the phone runs TWRP. The bootloader
# hangs or drops the connection on the long empty areas of the image, and only
# TWRP charges the phone at the same time.
#
# usage: mainline/flash-twrp.sh --delete-android [image]
set -eo pipefail
R=$(cd "$(dirname "$0")/.." && pwd)
[ "$1" = --delete-android ] || { sed -n '2,/^set -e/s/^# \{0,1\}//p' "$0"; exit 2; }
img=$(realpath "${2:-$R/out/mobian/mobian.img}"); dev=/dev/block/mmcblk0p23; parts=4
[ "$(adb get-state)" = recovery ] || { echo "the phone is not in TWRP"; exit 1; }
size=$(stat -c %s "$img"); mb=$((size / 1048576)); n=$((mb / parts))
[ $((n * parts * 1048576)) = "$size" ] || { echo "image size is not a multiple of $parts MiB"; exit 1; }
adb shell "grep -q PARTNAME=userdata /sys/block/mmcblk0/mmcblk0p23/uevent && [ -b $dev ]" || { echo "wrong partition table"; exit 1; }
adb shell "sync; umount /sdcard; umount /data; ! grep -qE 'userdata|mmcblk0p23' /proc/mounts" || { echo "userdata is in use"; exit 1; }
pack() { if command -v pigz >/dev/null; then pigz -1 -p 2; else gzip -1; fi; }
each() { local p=() i; for i in $(seq 0 $((parts - 1))); do "$1" "$i" & p+=($!); done; for i in "${p[@]}"; do wait "$i" || return 1; done; }
write() { dd if="$img" bs=1M skip=$(($1 * n)) count=$n status=none | pack | adb shell -T "gzip -dc | dd of=$dev bs=1M seek=$(($1 * n)) conv=notrunc 2>/dev/null"; }
here() { dd if="$img" bs=1M skip=$(($1 * n)) count=$n status=none | md5sum | cut -c1-32 > "$tmp/here$1"; }
there() { adb shell "dd if=$dev bs=1M skip=$(($1 * n)) count=$n 2>/dev/null | md5sum" | cut -c1-32 > "$tmp/there$1"; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
echo "== writing $mb MiB"; each here & sums=$!
each write || { echo "writing failed"; exit 1; }
adb shell 'sync; echo 3 > /proc/sys/vm/drop_caches'
echo "== comparing (${SECONDS} s)"; wait $sums; each there
for i in $(seq 0 $((parts - 1))); do [ -s "$tmp/there$i" ] && cmp "$tmp/here$i" "$tmp/there$i" || { echo "part $i differs"; exit 1; }; done
echo "== written and verified in ${SECONDS} s"

#!/bin/bash
# Boot an image from memory (nothing is written) and report what the phone does.
# If the test kernel dies, the watchdog restarts the installed system and the
# crash log is saved from /proc/last_kmsg.
# usage: [WANT="version 4.9"] scripts/test_boot.sh <boot image> <name for the logs>
R=$(cd "$(dirname "$0")/.." && pwd); IMG=$1; L=$R/out/logs/$2; mkdir -p "$R/out/logs"
state() { adb get-state 2>/dev/null || true; }
if ! fastboot devices | grep -q .; then adb reboot bootloader || exit 1; fi
for _ in $(seq 60); do fastboot devices | grep -q . && break; sleep 1; done
fastboot boot "$IMG" || exit 1
T=$SECONDS
while [ $((SECONDS - T)) -lt "${WAIT:-120}" ]; do
  s=$(state)
  if [ "$s" = recovery ] || [ "$s" = device ]; then
    v=$(adb shell cat /proc/version 2>/dev/null)
    [ -n "$v" ] && { [ "$s" = recovery ] && adb shell touch /tmp/keep; echo "after $((SECONDS - T)) s: $s: $v"; break; }
  fi
  sleep 1
done
[ -n "$v" ] || { echo "no adb after ${WAIT:-120} s; usb: $(lsusb | grep -iE '0bb4|0e8d|18d1')"; exit 2; }
if [ "$s" = device ]; then adb root >/dev/null 2>&1; sleep 2; timeout 10 adb wait-for-device; fi
adb shell cat /proc/last_kmsg > "$L-last_kmsg.txt" 2>/dev/null
adb shell dmesg > "$L-dmesg.txt" 2>/dev/null
case $v in *"${WANT:-echo-oss}"*) echo "RUNNING our kernel";; *) echo "our kernel is NOT running; crash log: $L-last_kmsg.txt"
  grep -aE 'Unable to handle|PC is at|Kernel panic|BUG' "$L-last_kmsg.txt" | cut -c1-160 | head; exit 3;; esac

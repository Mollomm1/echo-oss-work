#!/bin/bash
# Wait for the phone in fastboot, start an image from memory (nothing is written) and record its logs.
# usage: scripts/bringup_log.sh <boot image made by debug_boot.py> <name for the logs>
R=$(cd "$(dirname "$0")/.." && pwd); L=$R/out/logs/$2; mkdir -p "$R/out/logs"
for _ in $(seq "${WAIT_FASTBOOT:-1500}"); do fastboot devices | grep -q . && break; sleep 1; done
fastboot devices | grep -q . || { echo "no phone in fastboot"; exit 1; }
fastboot boot "$1" || exit 1
T=$SECONDS
until [ "$(adb get-state 2>/dev/null)" = device ]; do
  [ $((SECONDS - T)) -gt 150 ] && { echo "no adb after 150 s: $(adb devices | sed -n 2p)"; exit 2; }
  sleep 1
done
echo "adb after $((SECONDS - T)) s"
# the link drops when Android switches the USB mode, so each log is collected in short rounds
for i in $(seq 9); do
  timeout 20 adb shell 'logcat -d -b all -v threadtime' > "$L-logcat.new" 2>/dev/null && [ -s "$L-logcat.new" ] && mv "$L-logcat.new" "$L-logcat-$i.txt"
  timeout 10 adb shell dmesg > "$L-dmesg.new" 2>/dev/null && [ -s "$L-dmesg.new" ] && mv "$L-dmesg.new" "$L-dmesg-$i.txt"
  [ "$(timeout 5 adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && { echo "boot completed after $((SECONDS - T)) s"; break; }
  sleep 5
done
timeout 10 adb shell getprop > "$L-getprop.txt"; timeout 10 adb shell ps -A > "$L-ps.txt" 2>/dev/null || timeout 10 adb shell ps > "$L-ps.txt"
ls -la "$L"-*

#!/bin/bash
# Start a LineageOS 18.1 test build from memory and record its logs. Expects TWRP in the boot partition, so a
# start that fails ends in TWRP, where the kernel log of the failed start is still available.
# usage: scripts/boot18.sh <boot.img> <name for the logs> [seconds to wait for Android, default 420]
R=$(cd "$(dirname "$0")/.." && pwd); IMG=$1; L=$R/out/logs/$2; MAX=${3:-420}; mkdir -p "$R/out/logs"
rm -f "$L"-*
[ -n "$(adb devices | sed -n 2p)" ] && adb reboot bootloader
for _ in $(seq 60); do fastboot devices | grep -q . && break; sleep 1; done
fastboot boot "$IMG" || exit 1
T=$SECONDS; first=
# record both logs as they grow, across lost connections, until this script ends or the phone leaves Android
follow() { while :; do [ "$(adb get-state 2>/dev/null)" = device ] && adb exec-out "$1" >> "$2" 2>/dev/null; sleep 1; done; }
follow 'logcat -b all -v threadtime' "$L-logcat.txt" & A=$!
follow 'dmesg -w' "$L-dmesg.txt" & B=$!
trap 'kill $A $B 2>/dev/null; pkill -P $A; pkill -P $B; wait 2>/dev/null' EXIT
while [ $((SECONDS - T)) -lt "$MAX" ]; do
  sleep 2
  case $(adb get-state 2>/dev/null) in
  recovery)
    echo "back in TWRP after $((SECONDS - T)) s"
    sleep 7; adb wait-for-recovery  # TWRP drops the connection once
    adb exec-out cat /proc/last_kmsg > "$L-last_kmsg.txt"
    adb exec-out 'cat /sys/fs/pstore/*' > "$L-pstore.txt" 2>/dev/null
    grep -aE 'Unable to handle|PC is at|Kernel panic|init: .*(FATAL|Failed|panic|reboot)' "$L-last_kmsg.txt" | cut -c1-200 | tail -20
    ls -la "$L"-*; exit 3;;
  device)
    [ -n "$first" ] || { first=1; echo "adb after $((SECONDS - T)) s"; }
    [ "$(timeout 5 adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && { echo "Android is up after $((SECONDS - T)) s"; ok=1; break; }
    sleep 3;;
  *) fastboot devices | grep -q . && { echo "back in the bootloader after $((SECONDS - T)) s"; exit 4; };;
  esac
done
sleep 5
timeout 10 adb shell getprop > "$L-getprop.txt"; timeout 10 adb shell ps -A > "$L-ps.txt"
timeout 10 adb shell 'ls /data/tombstones; service list' > "$L-services.txt"
ls -la "$L"-*
[ -n "$ok" ] || { echo "Android is not up after $MAX s"; exit 2; }

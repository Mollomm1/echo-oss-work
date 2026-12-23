#!/bin/bash
# Start a mainline test image from memory (nothing is written) and wait for its shell on USB.
# If it dies, the watchdog restarts the installed Android and the kernel log is read from there.
# usage: mainline/test.sh <boot image> <name for the logs>
R=$(cd "$(dirname "$0")/.." && pwd); IMG=$1; L=$R/out/logs/ml-$2; IP=172.16.42.1
ser() { python3 "$R/mainline/run.py" "$@"; }
if ! fastboot devices | grep -q .; then
  if lsusb -d 18d1:d001 >/dev/null; then ser -t 3 'rebootto bootloader' >/dev/null 2>&1; else adb reboot bootloader </dev/null || exit 1; fi
fi
for _ in $(seq 40); do fastboot devices | grep -q . && break; sleep 1; done
fastboot devices | grep -q . || { echo "the phone did not reach fastboot"; exit 4; }
fastboot boot "$IMG" || exit 1
T=$SECONDS
while [ $((SECONDS - T)) -lt "${WAIT:-150}" ]; do
  if lsusb -d 18d1:d001 >/dev/null 2>&1; then
    ser -t 30 'touch /tmp/stay; true' >/dev/null
    echo "after $((SECONDS - T)) s: mainline is running, use mainline/run.py CMD (network: $(ping -c1 -W1 $IP >/dev/null 2>&1 && echo yes || echo no))"
    ser -t 40 dmesg > "$L-dmesg.txt"; ser 'uname -a'; exit 0
  fi
  s=$(adb get-state 2>/dev/null)
  if [ "$s" = device ] || [ "$s" = recovery ]; then
    echo "after $((SECONDS - T)) s: back in Android ($s), saving the crash log"
    sleep 3; adb shell 'cat /sys/fs/pstore/console-ramoops*' </dev/null > "$L-console.txt" 2>&1
    adb shell 'cat /sys/fs/pstore/dmesg-ramoops*' </dev/null > "$L-panic.txt" 2>&1
    wc -c "$L-console.txt" "$L-panic.txt"; exit 3
  fi
  sleep 1
done
echo "nothing after ${WAIT:-150} s; usb: $(lsusb | grep -iE '0bb4|0e8d|18d1')"; exit 2

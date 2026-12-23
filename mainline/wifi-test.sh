#!/bin/bash
# Load the Wi-Fi driver on the running test system while its kernel log is copied to the computer.
# usage: mainline/wifi-test.sh <log name> [modules to load, default: wlan_gen2]
R=$(cd "$(dirname "$0")/.." && pwd); L=$R/out/logs/ml-$1.txt; shift
python3 "$R/mainline/push.py" "$R/out/mainline-wifi.tgz" /tmp/w.tgz || exit 1
python3 "$R/mainline/run.py" -t 30 'tar xzf /tmp/w.tgz -C / && rm /tmp/w.tgz; dmesg -c >/dev/null; dmesg -n 8
  nc -ll -p 9001 -e cat /dev/kmsg </dev/null >/dev/null 2>&1 &' || exit 1
sleep 0.5; python3 "$R/mainline/klog.py" "$L" 60 & N=$!
sleep 1
for m in ${*:-wlan_gen2}; do timeout 45 python3 "$R/mainline/run.py" -t 40 "timeout 30 modprobe $m; echo $m \$?"; done
sleep 4; timeout 10 python3 "$R/mainline/run.py" -t 5 'ls /sys/class/net; killall cat'
kill $N 2>/dev/null; wc -l "$L"

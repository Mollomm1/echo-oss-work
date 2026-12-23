#!/bin/bash
# Start Mobian on the phone from memory, with its disk on this computer (over USB).
# Changes go to out/mobian/session.qcow2; the image itself stays as it was built.
# usage: mainline/mobian-usb.sh [--keep]     --keep: continue with the changes of the last session
R=$(cd "$(dirname "$0")/.." && pwd); D=$R/out/mobian; IP=172.16.42.2
if ! fastboot devices | grep -q .; then
  if lsusb -d 18d1:d001 >/dev/null; then
    python3 "$R/mainline/run.py" -t 3 'rebootto bootloader' >/dev/null 2>&1 ||
    ssh -i "$D/dev-key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=3 mobian@172.16.42.1 sudo systemctl reboot --reboot-argument=bootloader 2>/dev/null
  else adb reboot bootloader </dev/null || exit 1; fi
fi
for _ in $(seq 60); do fastboot devices | grep -q . && break; sleep 1; done
fastboot devices | grep -q . || { echo "the phone did not reach fastboot"; exit 4; }
# only now: a running Mobian needs its disk until it is down
pkill -f "qemu-nbd.*$D/session.qcow2"; sleep 0.5
[ "$1" = --keep ] || { rm -f "$D/session.qcow2"; qemu-img create -q -f qcow2 -F raw -b "$D/mobian.img" "$D/session.qcow2"; }
fastboot boot "$R/out/mainline-mobian-usb.img" || exit 1
T=$SECONDS
until ip -4 -o addr show | grep -q "inet $IP/"; do [ $((SECONDS - T)) -gt 60 ] && { echo "no USB network"; exit 2; }; sleep 0.3; done
setsid qemu-nbd -b $IP -p 10809 -f qcow2 --cache=writeback --discard=unmap -t -e 2 "$D/session.qcow2" </dev/null >"$R/out/logs/nbd.log" 2>&1 &
echo "after $((SECONDS - T)) s: disk served"
until ssh -i "$D/dev-key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=2 -o BatchMode=yes mobian@172.16.42.1 true 2>/dev/null; do
  [ $((SECONDS - T)) -gt 150 ] && { echo "no SSH after 150 s"; cat "$R/out/logs/nbd.log"; exit 3; }; sleep 1; done
echo "after $((SECONDS - T)) s: SSH works"

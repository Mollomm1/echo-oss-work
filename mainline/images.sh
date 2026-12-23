#!/bin/bash
# Pack the images for "fastboot boot" from the newest kernel build.
#   out/mainline-test.img        test system, CPU speed fixed
#   out/mainline-test-dvfs.img   test system, CPU speed changes with the load
#   out/mainline-mobian-usb.img  Mobian from a disk image on the computer
#   out/mainline-boot.img        for the boot partition: Mobian installed on the
#                                phone, in the partitions userdata and system
#   out/mainline-wifi.tgz        modules, firmware and calibration for the test
#                                system (private: holds the phone's addresses)
set -e
cd "$(dirname "$0")/.."
A=ignore_loglevel
I=out/mainline-initramfs.gz
mainline/mkinitramfs.sh out/mainline-busybox $I out/mainline-extra
mk() { python3 -I mainline/mkboot.py out/mainline/Image.gz-dtb $I "$@"; }
mk out/mainline-test.img $A cpufreq.off=1
mk out/mainline-test-dvfs.img $A
mk out/mainline-mobian-usb.img $A echo.root=nbd
mk out/mainline-boot.img quiet echo.root=join:/dev/mmcblk0p23,/dev/mmcblk0p21
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; F=$T/lib/firmware/mediatek/mt6735
mkdir -p $F/nvram $T/lib/modules; cp -a out/mainline/modroot/lib/modules/. $T/lib/modules/
for f in ROMv2_lm_patch_1_0_hdr.bin ROMv2_lm_patch_1_1_hdr.bin WIFI_RAM_CODE_6735 WMT_SOC.cfg; do
  cp out/stock-system/vendor/firmware/$f $F/
done
cp out/mobian/nvram/* $F/nvram/
tar -C "$T" --owner=0 --group=0 -czf out/mainline-wifi.tgz lib
ls -l out/mainline-wifi.tgz

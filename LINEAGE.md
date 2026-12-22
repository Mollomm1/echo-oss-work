# LineageOS 14.1 for the ECHO Moon (V4701_FR1)

Android 7.1.2 on our own 3.18.41 kernel ([KERNEL.md](KERNEL.md)). The sources of LineageOS are not
modified. The hardware libraries (graphics, camera, audio, sensors, secure world) are those of the stock
Android 7.0 system, and a few small shims provide what changed between 7.0 and 7.1. The device tree follows
the one for the Unihertz Jelly Pro (MT6737T) and uses modules of `device/mediatek/common`, both by
LineageOS-MediaTek.

## State

First booted on 2026-12-22. This is an early version.

| Part | State |
|---|---|
| Boot, display, touch, setup wizard | works |
| Wi-Fi | connects |
| Cameras, accelerometer, light, proximity | detected, not tried yet |
| Sound, microphone, Bluetooth, video, flash, torch, deep sleep, GPS, headset, USB OTG, microSD | not tried yet |
| Modem (SIM, calls, mobile data) | not supported, its service stops with an error |
| Fingerprint reader | no driver |
| SELinux | **permissive**: violations are logged, not blocked |
| Encryption of /data | **off**, not tried yet (stock encrypts) |

Builds are signed with the public test keys of Android.

## Install

Erases everything on the phone. Make a backup first ([RESTORE.md](RESTORE.md)).

1. With an unlocked bootloader, install TWRP: `fastboot flash recovery twrp-V4701_FR1.img`
2. In TWRP: Wipe > Format Data. Then restart TWRP.
3. Copy the zip to the phone, or use `adb sideload`, and install it.
4. Restart. The first start takes about four minutes.

The zip writes `system` and `boot` only.

## Build

Needs Docker, about 20 GB for the sources and 45 GB for the build.

    scripts/setup_lineage.sh       # sources, without the parts for other phones
    scripts/build_lineage.sh       # the installable zip; the limits are described in the script

Before that, build the kernel and the `echo-twrp` container, and unpack the stock system into
`out/stock-system`. `scripts/extract_blobs.py` takes the files in `lineage/proprietary-files.txt` from
there; they are not in this repository. `scripts/blob_deps.py` helps to extend that list.

`scripts/check_symbols.py` plays the dynamic linker over the finished image and lists missing libraries and
symbols. Two files have gaps in the stock system too: `libh264enc_sb.ca7.so` and `libmnl.so`.

## Debugging a start

    scripts/debug_boot.py BOOT.img ~/.android/adbkey.pub out/debug.img
    scripts/bringup_log.sh out/debug.img NAME

The first makes a copy of the boot image that trusts this computer's adb key: never install or share it. The
second starts it with `fastboot boot`, which writes nothing, and saves the logs to `out/logs/`.

## Notes

- A shim can have the right symbol and still be wrong: `VendorTagDescriptor::getAllSectionNames()` returns a
  list in 7.0 and a pointer in 7.1, under the same name.
- `vendor/thh/soter.raw` is the secure world's operating system. Without it `keystore` waits forever.
- `device/mediatek/common/common.mk` is not used, because it turns off adb authentication.
- Stock announces a gyroscope that the phone does not have.

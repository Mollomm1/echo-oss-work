# LineageOS 18.1 for the ECHO Moon (V4701_FR1)

Android 11 on our own 3.18.41 kernel ([KERNEL.md](KERNEL.md)). The drivers for graphics, camera, audio, video,
sensors and the secure world are still those of the stock Android 7.0 system. The older port, LineageOS 14.1, is
described in [LINEAGE.md](LINEAGE.md) and stays as the way back.

## State

First started and tested on 2026-12-23. This is an early version.

| Part | State |
|---|---|
| Boot (about 50 s, the first one 65 s), display, touch, rotation, brightness, setup wizard | works |
| Cameras (both), flash, torch | work |
| Video recording | works, 720p at 30 frames/s in MPEG-4 with sound |
| Video playback | works, H.264 up to 1080p decoded by the hardware |
| Accelerometer, light sensor | work |
| Wi-Fi | works (2.4 GHz, 5 GHz networks are found) |
| Bluetooth with sound | works |
| File transfer over USB (MTP), adb | work |
| Screen lock (PIN) and key storage in the secure world | work |
| Speaker, headset, vibration | work |
| Microphone | records with the camera; nobody has listened to a recording yet |
| GPS | the receiver answers; indoors it sees no satellites, never tried outdoors |
| Proximity sensor | not tried with an object |
| Deep sleep | nothing but the USB cable keeps the phone awake; not tried without the cable |
| USB OTG, microSD, Wi-Fi hotspot | not tested |
| Modem (SIM, calls, mobile data) | not supported; there is no dialer and no SMS app |
| Fingerprint reader | no driver |
| FM radio, protected video (Widevine) | left out |
| SELinux | **permissive**: violations are logged, not blocked |
| Encryption of /data | **off** (stock encrypts) |

12800 random inputs in ten apps (`monkey`), 8400 of them on a kernel with memory checks, ended without a crash
of the system or a warning of the kernel. The home screen app crashed once, when it was left while it was
placing its first widget; it restarts by itself. The music app stops when its question for storage access is
cancelled. Both are mistakes of these apps, not of the port.

Builds are signed with the public test keys of Android.

## Install

Erases everything on the phone. Make a backup first ([RESTORE.md](RESTORE.md)).

1. With an unlocked bootloader, install TWRP: `fastboot flash recovery twrp-V4701_FR1.img`
2. In TWRP: Wipe > Format Data. Then restart TWRP.
3. Copy the zip to the phone and install it (about two minutes).
4. Restart.

The zip writes `system` and `boot` only. To update, install the new zip over the old one; the data stays.
To go back to 14.1, do the same with its zip, including Format Data.

## Build

Needs Docker, about 40 GB for the sources and 75 GB for the build, and 8.5 GB of memory (`MEM=`) plus swap.

    scripts/setup_kernel.sh                                 # kernel source and patches
    scripts/kmake.sh kernel11 V4701_FR1_defconfig           # then: scripts/kmake.sh kernel11
    scripts/setup_lineage18.sh                              # sources and lineage-18.1/patches
    scripts/build_stock_binder.sh                           # see "How it works"
    scripts/build_lineage18.sh bacon                        # the installable zip

`build_stock_binder.sh` also needs the sources of LineageOS 14.1 (`scripts/setup_lineage.sh`). The stock system must
be unpacked into `out/stock-system`. `scripts/extract_blobs18.py` takes the files in
`lineage-18.1/proprietary-files.txt` from there; they are not in this repository.

`scripts/check_symbols18.py SYSTEM_DIR out/lineage18-vendor` plays the dynamic linker over the finished image.
Two files have gaps in the stock system too: `libh264enc_sb.ca7.so` and `libmnl.so`.

## Test builds

    ECHO_TEST_BUILD=true scripts/build_lineage18.sh
    scripts/flash18.sh NAME         # writes system, starts the boot image from memory, saves the logs
    scripts/boot18.sh BOOT.img NAME # only the start
    scripts/push18.sh FILE ...      # replaces single files

A test build makes no sound at all (`ro.audio.silent`), and adb is open as root for every computer: never
install one for daily use and never share it. When `boot` holds TWRP too, a start that fails ends in TWRP, where
the kernel log is still readable. `scripts/boot18_debug.py` makes a boot image with more kernel messages.

## How it works

The stock drivers expect the libraries of Android 7. Instead of a shim for each difference they get the original
libraries: those lie in `/vendor/lib{,64}/stock7`, and the linker namespace `stock7` shows them only to stock
files. Both sides share just the C library, `liblog`, `libz` and the OpenGL ES front ends. Stock programs are in
`/vendor/bin/stock7`. Android itself reaches the drivers through the HIDL services of the source tree, which run
next to them. Only a few things needed more:

- **Binder** (`patches/stock-binder-android-11.patch`): Android 11 changed the messages between programs. The
  `libbinder` of Android 7 is rebuilt with the new format. It also starts threads when a stock library offers a
  service, because the new HIDL services do not have any; without them video recording waited forever.
- **Function tables**: `audio_hw_device` got a function in the middle after Android 7. It is moved to the end
  (`hardware_libhardware.patch`), and the structures for audio routes are passed in their old form
  (`hardware_interfaces.patch`).
- **`TARGET_PROCESS_SDK_VERSION_OVERRIDE`**: stock programs and the services with stock drivers count as Android 7
  programs. Android 11 stops newer ones for mistakes that were harmless then.
- **`PRODUCT_ENFORCE_VINTF_MANIFEST_OVERRIDE`**: otherwise each lookup of a service that does not exist waits a
  second. One happened at every touch, which turned taps into long presses.
- **`configs/mediaswcodec.policy`**: the sandbox of the software decoders must allow what the stock graphics
  library does when it is loaded. Without it, video thumbnails crashed the decoder.
- **Shared storage** (`fs/sdcardfs` in the kernel): Android 11 reaches it through a service that sets the time of a
  file with each change of its size. The old driver refused that, and every download stopped at 0 bytes. It also
  did not know the mount option `unshared_obb`, so `Android/obb` was missing. `system_core.patch` moves this option
  to the front, because Android leaves options out from the end until the kernel accepts the rest.
- **`build_make.patch`**: makes the installable zip without a recovery image. The phone keeps TWRP; the recovery of
  Android 11 would not fit.
- **Changed stock file** (`blob-patches.txt`): `GuiExtPool::alloc()` in `libgui_ext.so` always fails, as in the port
  to 14.1. The video decoder then takes its normal path.

## Notes

- The camera service still has the old camera interface (HAL1). Android 12 removed it, so 18.1 is the last version
  that is reasonable on this phone.
- The sensor service needs the group `input`, because the values of the accelerometer come from `/dev/input`.
- Android starts a shell on the serial port of every `userdebug` build and shows a notification about it.
  `init.mt6735.rc` stops that shell.
- `vendor/thh/soter.raw` is the secure world's operating system. Without it, screen lock and key storage fail.
- The kernel needs `patches/kernel-3-android-11.patch` (three binder devices, USB functions for MTP and adb, shared
  storage, battery values). The same kernel also starts LineageOS 14.1.

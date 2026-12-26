# LineageOS 18.1 for the ECHO Moon (V4701_FR1)

Android 11 on our own 3.18.41 kernel ([KERNEL.md](KERNEL.md)). The drivers for graphics, camera, audio, video,
sensors and the secure world are still those of the stock Android 7.0 system. The older port, LineageOS 14.1, is
described in [LINEAGE.md](LINEAGE.md) and stays as the way back.

## State

First started and tested on 2026-12-23, encryption and SELinux enforcement added on 2026-12-25. This is an early version.

| Part | State |
|---|---|
| Boot (about 50 s, the first one 70 s), display, touch, rotation, brightness, setup wizard | works |
| Cameras (both), flash, torch | work |
| Video recording | works, 720p at 30 frames/s in MPEG-4 with sound |
| Video playback | works, H.264 up to 1080p decoded by the hardware |
| Accelerometer, light sensor | work |
| Wi-Fi | works (2.4 GHz, 5 GHz networks are found), reconnects while the screen is off |
| Bluetooth with sound | works |
| File transfer over USB (MTP), adb | work |
| Screen lock (PIN) and key storage in the secure world | work |
| Speaker, headset, vibration | work |
| Microphone | records with the camera; nobody has listened to a recording yet |
| GPS | the receiver answers; indoors it sees no satellites, never tried outdoors |
| Proximity sensor | not tried with an object |
| Charging while switched off | battery picture; holding POWER starts the phone |
| Deep sleep | works, 4 % of the battery in a night with Wi-Fi connected; see "Standby" |
| USB OTG, microSD, Wi-Fi hotspot | not tested |
| Modem (SIM, calls, mobile data) | not supported; there is no dialer and no SMS app |
| Fingerprint reader | no driver |
| FM radio, protected video (Widevine) | left out |
| SELinux | enforcing, no domain left permissive; see "SELinux" |
| Overheating | warning at 57 °C, orderly shutdown before the kernel cuts the power; see "Heat" |
| Encryption of /data | works (file-based, keys protected by the secure world and the PIN); see "Encryption" |

12800 random inputs in ten apps (`monkey`), 8400 of them on a kernel with memory checks, ended without a crash
of the system or a warning of the kernel. They found two mistakes of LineageOS itself, which are corrected here:

- The home screen crashed when it was left while it was placing its first widget: the widget service of Android stumbled
  over a widget that has a number, but is not chosen yet (`lineage-18.1/patches/frameworks_base.patch`).
- The music app crashed when its question for the microphone (visualizer) went away without an answer, and when it was
  opened without access to the storage. A missing answer to its question for the storage counted as a yes, and rotating
  the phone during that question led to an empty screen (`lineage-18.1/patches/packages_apps_Eleven.patch`).

Builds are signed with the public test keys of Android.

## Install

Erases everything on the phone. Make a backup first ([RESTORE.md](RESTORE.md)).

1. With an unlocked bootloader, install TWRP **3.7.0-2** or newer (it shows 3.7.0_9-2):
   `fastboot flash recovery twrp-V4701_FR1.img`
2. In TWRP: Wipe > Format Data. Then restart TWRP.
3. Advanced > ADB Sideload, then on the computer `adb sideload lineage-18.1-….zip` (a few minutes). A zip copied
   to the phone after step 2 works too; the first start deletes it.
4. Restart.

The zip writes `system` and `boot` only. To update, install the new zip over the old one with ADB Sideload; the data
stays. The version of 2026-12-23 had no encryption: coming from there, all steps are needed, including Format Data.
The installer stops before it writes anything when TWRP is too old or the data is not encrypted.

To go back to 14.1, do the same with its zip, including Format Data.

## Encryption

Each file in `/data` is encrypted with AES-256. Set a PIN, pattern or password: only then are the files of the user
(photos, app data) closed after a start until it is entered, even for root. Without one, they open by themselves at
each start. A forgotten PIN means that the files are lost.

- TWRP cannot open the data, so it cannot back it up either, and file transfer in TWRP is empty. Wipe > Format Data and
  a factory reset work, also from the settings of Android.
- When Android cannot open or format one of its partitions, it goes to TWRP, which says so and erases nothing. The
  version of 2026-12-23 orders TWRP to erase `/data` in that case, and TWRP 3.7.0-1 does so without asking.
- Do not start the first TWRP (3.7.0-1) with encrypted data. It hangs or restarts over and over, and writes into the
  encrypted folders. The kernel skips what it left there, and the check at the next start removes it.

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

## SELinux

The policy is in `lineage-18.1/device/sepolicy`. Each stock service has a domain of its own with only the rights it
was seen to use. The calibration partitions keep the labels of the stock system, so nothing on them is rewritten, and
only the services that need them can read them. Android's own bans (neverallow) are checked in the build. Two patches,
`system_sepolicy.patch` and `device_lineage_sepolicy.patch`, let the media server offer the old camera interface.

    scripts/check_sepolicy18.sh [userdebug|user]    # compiles the policy and runs the checks in 5 seconds
    scripts/avc.py LOG...                           # sums up what was denied in saved logs

A few denials are normal: apps that ask for the list of network interfaces (Android 11 forbids it), and the media
scanner after `screencap` into `/data/local/tmp`.

Android uses `/vendor/etc/selinux/precompiled_sepolicy`; replacing `/sepolicy` on the phone has no effect. For a test
start without enforcement, add `androidboot.selinux=permissive` with `scripts/boot18_debug.py`, or run
`adb shell setenforce 0` on a test build.

## Standby

Measured over a night without the cable, connected to a home network: **from 100 to 96 % in 10 hours 38 minutes**, which is
5 to 7 mA of the 1800 mAh battery. A test of 20 minutes with the charge counter of the power chip gave 11 mA. The first
version of 18.1 needed 94 mA in the same test (19 hours). Three things were wrong:

- **Wi-Fi woke the phone about once a second.** Android tells the driver through `wpa_supplicant` when the screen goes
  off, but the part that passes this on (`lineage-18.1/device/wifi`) was missing. Now the chip itself drops what a
  sleeping phone does not need: mDNS, SSDP, NetBIOS and other calls to everybody. ARP, DHCP, the upkeep of IPv6 and
  everything addressed to the phone still pass, so it answers while it sleeps, and messages arrive. An app that holds a
  multicast lock keeps receiving multicast, as Android intends.
- **The unused modem kept a clock running.** The start leaves its requests for the 26 MHz clock and for its supply on.
  Only switching the modem off takes them back, and nobody ever switched it on.
- **Wi-Fi came back only with the screen on**, because Android was not told that the chip can look for known networks by
  itself (`config_wifi_background_scan_support`).

The first two are in `patches/kernel-5-sleep.patch`. To see what wakes the phone, look for `[SPM] wake up by` in `dmesg`:
`CONN2AP` is Wi-Fi or Bluetooth, `EINT` the clock or a button. `debug_flag = 0x9f` means that the deepest sleep was
reached. With the USB cable connected the phone never sleeps; use adb over Wi-Fi.

## Heat

The kernel slows the processor down from 66 °C and limits the charging from 40 °C on the board. If that is not enough, it
cuts the power: at 117 °C (processor), 95 °C (board) or 60 °C (battery). Android did not know any of these temperatures. The
stock program `thermald` only told an app that the stock system has, so it is gone. `lineage-18.1/device/thermal` is a
temperature service for Android 11 instead:

| Sensor | Warning on the screen | Android switches the phone off |
|---|---|---|
| Processor | - | 100 °C, like the stock system |
| Board, next to the processor | 57 °C | 75 °C |
| Battery | - | 58 °C |

It needs three readings in a row before it switches the phone off, and does not wake a sleeping phone. `dumpsys
thermalservice` shows the temperatures. With all four cores at full load for eight minutes, the screen on and the
cable in, the board reached 40 °C and the processor 50 °C; at rest they had 27 and 29 °C.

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
  service, because the new HIDL services do not have any; without them video recording waited forever. And it opens
  shared memory under the name that Android 11 gives it (`/dev/ashmem` and the ID of the start).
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
- **Encryption** (`patches/kernel-4-file-encryption.patch`): the kernel has an early version of the ext4 encryption.
  The patch adds the later fixes Android relies on, for example that names become readable when the key arrives. The
  key service in the secure world crashed on the first key of `/data`, because it learns the algorithm only from a
  parameter that Android 11 leaves out; `system_keymaster.patch` adds it.
- **First start** (`clean_media.sh`): Android needs an empty `/data/media/0` to encrypt it, but TWRP creates one with
  its settings in it. This script clears it before the keys are made, and only then.
- **Charging while switched off**: LineageOS brings the program with the battery picture, but nothing starts it.
  `init.mt6735.rc` does, and `system_core.patch` lets it switch the light of the display.
- **Changed stock files** (`blob-patches.txt`): `GuiExtPool::alloc()` in `libgui_ext.so` always fails, as in the port
  to 14.1. The video decoder then takes its normal path. `teei_daemon`, which looks after the secure world, waited
  forever because it does not know file encryption.

## Notes

- The camera service still has the old camera interface (HAL1). Android 12 removed it, so 18.1 is the last version
  that is reasonable on this phone.
- The sensor service needs the group `input`, because the values of the accelerometer come from `/dev/input`.
- Android starts a shell on the serial port of every `userdebug` build and shows a notification about it.
  `init.mt6735.rc` stops that shell.
- `vendor/thh/soter.raw` is the secure world's operating system. Without it, screen lock and key storage fail.
- The kernel needs `patches/kernel-3-android-11.patch` (three binder devices, USB functions for MTP and adb, shared
  storage, battery values), `patches/kernel-4-file-encryption.patch` and `patches/kernel-5-sleep.patch`. With only the
  first of them it also started LineageOS 14.1; with the others that was not tried.

# LineageOS 14.1 for the ECHO Moon (V4701_FR1)

Android 7.1.2 on our own 3.18.41 kernel ([KERNEL.md](KERNEL.md)). The sources of LineageOS are not
modified. The hardware libraries (graphics, camera, audio, sensors, secure world) are those of the stock
Android 7.0 system, and a few small shims provide what changed between 7.0 and 7.1. The device tree follows
the one for the Unihertz Jelly Pro (MT6737T) and uses modules of `device/mediatek/common`, both by
LineageOS-MediaTek.

## State

First booted and tested on 2026-12-22. This is an early version.

| Part | State |
|---|---|
| Boot, display, touch, brightness, setup wizard | works |
| Wi-Fi | works |
| Bluetooth | switches on and finds devices; sound over Bluetooth not tried yet |
| Speaker, microphone, vibration | work |
| Cameras (both), torch | work; a photo with flash not judged yet |
| Video recording | works, 720p at 30 frames/s in MPEG-4 (see the notes) |
| Video playback | works, decoded by the hardware |
| Accelerometer, light sensor | work |
| Proximity sensor | reports values, not tried with an object |
| Deep sleep | works |
| GPS | the receiver answers; indoors it sees no satellites, not tried outdoors yet |
| Headset, USB OTG, microSD, Wi-Fi hotspot | not tried yet |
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

The zip writes `system` and `boot` only. To update, install the new zip over the old one; the data stays.

## Build

Needs Docker, about 20 GB for the sources and 45 GB for the build.

    scripts/setup_lineage.sh       # sources, without the parts for other phones
    scripts/build_lineage.sh       # the installable zip; the limits are described in the script

Before that, build the kernel and the `echo-twrp` container, and unpack the stock system into
`out/stock-system`. `scripts/extract_blobs.py` takes the files in `lineage/proprietary-files.txt` from
there; they are not in this repository. `scripts/blob_deps.py` helps to extend that list.

`scripts/check_symbols.py` plays the dynamic linker over the finished image and lists missing libraries and
symbols. Two files have gaps in the stock system too: `libh264enc_sb.ca7.so` and `libmnl.so`.

Matching symbols are not enough, so two more scripts compare what the stock libraries expect with what
LineageOS has. Run both after changing the list of files:

- `scripts/check_object_sizes.py`: how much memory a stock library reserves for an object, against what the
  constructor in LineageOS fills. Too little means damaged memory and a crash somewhere else.
- `scripts/check_vtables.py`: classes whose list of virtual functions changed between 7.0 and 7.1. Two hits
  are known and harmless: `IProducerListener` in `libcameraservice.so` (only used by newer camera drivers
  than this phone has) and `libgui_ext.so` (switched off, see below).

## Debugging a start

    scripts/debug_boot.py BOOT.img ~/.android/adbkey.pub out/debug.img
    scripts/bringup_log.sh out/debug.img NAME

The first makes a copy of the boot image that trusts this computer's adb key: never install or share it. The
second starts it with `fastboot boot`, which writes nothing, and saves the logs to `out/logs/`.

## Changes to the stock libraries

`lineage/blob-patches.txt` lists the changed bytes. `scripts/extract_blobs.py` applies them and stops if the
file is not the expected one.

- `Surface` and `GraphicBufferMapper` are larger in 7.1. The stock libraries reserved the old size, and the
  camera service crashed when changing from photo to video.
- `GuiExtPool::alloc()` in `libgui_ext.so` always fails now. It hands over an object with the function list
  of 7.0, which crashed the whole display service at every video. The video decoder then takes its normal path.

## Notes

- Video is recorded in MPEG-4, as in the stock system. The hardware can also encode H.264, but at 720p it
  reaches only 12 to 13 frames/s, against 30 in MPEG-4 in the same light. The camera app has its own default
  for this, separate from `media_profiles.xml`; both are set.
- `init.echo.rc` gives the media services the groups of the stock system, because the stock camera and video
  libraries open `/dev/MTK_SMI`. init keeps the first definition of a service.
- `lineage/device/healthd` corrects the battery voltage, which this kernel reports in mV.
- The MediaTek camera stops the preview for every photo. The settings in `overlay/packages/apps/Snap` make
  the camera app start it again.
- A shim can have the right symbol and still be wrong: `VendorTagDescriptor::getAllSectionNames()` returns a
  list in 7.0 and a pointer in 7.1, under the same name.
- `vendor/thh/soter.raw` is the secure world's operating system. Without it `keystore` waits forever.
- `device/mediatek/common/common.mk` is not used, because it turns off adb authentication.
- Stock announces a gyroscope that the phone does not have.

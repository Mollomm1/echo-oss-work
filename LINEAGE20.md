# LineageOS 20 for the ECHO Moon (V4701_FR1)

Android 13 on Linux 4.9 ([KERNEL.md](KERNEL.md), "Linux 4.9"). As in [LineageOS 18.1](LINEAGE18.md), the drivers for
graphics, camera, audio, video, sensors and the secure world are still those of the stock Android 7.0 system.

## State

First started on 2026-12-26. Test version of 2026-12-27: [release](https://github.com/Mollomm1/echo-oss-work/releases/tag/lineage-20.0-20261227).

| Part | State |
|---|---|
| Boot (about 65 s, the first one 95 s), display output, screen brightness, quick settings | works |
| Installation with a zip in TWRP | works |
| Cameras (both), photo and video | work through the new camera interface; video is 720p in MPEG-4 with sound, about 25 frames/s in a dark room |
| Video playback | H.264 up to 1080p, HEVC and VP9 up to 720p in hardware without dropped frames; software decoding works too: VP9 1080p drops up to 3 % of the frames, AV1 480p about 10 % |
| Screen recording | works |
| Wi-Fi | works: joins a network, internet access without lost packets |
| Bluetooth | starts; no device connected yet |
| Accelerometer, light sensor, proximity sensor, temperatures | deliver data |
| Speaker, headset | playback runs, tested muted only |
| Microphone | delivers a signal |
| Vibration | the motor gets its supply for the requested time |
| Encryption of /data, PIN | work: before the PIN is entered the files stay closed, a wrong PIN is refused |
| SELinux | enforcing, no domain left permissive |
| Standby | works: with the screen off the phone was awake for a few seconds in 15 minutes. With the cable plugged in it stays awake; the stock battery driver is written that way |
| File transfer over USB (MTP) | the computer sees the phone |
| Touch, picture on the real screen | work |
| Buttons, sound | not judged by a person yet |
| Charging while switched off, headset buttons, Bluetooth sound | not tested yet |
| Modem (SIM, calls, mobile data), GPS | not supported |
| Fingerprint reader, FM radio, protected video (Widevine) | left out |

## Install

Erases everything on the phone. The steps are those of [LineageOS 18.1](LINEAGE18.md#install), with TWRP 3.7.0-2 or newer
and the zip of this version. Coming from 18.1, Format Data is needed too: keeping its data is not tested.
[LINEAGE18.md](LINEAGE18.md#encryption), "Encryption", applies here as well.

## Build

Needs Docker, about 65 GB for the sources, 75 GB for the build, and 9.5 GB of memory (`MEM=`) plus 30 GB of swap.

    scripts/setup_kernel49.sh                               # kernel source and patches
    export TREE=m5c-4.9
    scripts/kmake.sh k49 V4701_FR1_defconfig && scripts/kmake.sh k49 Image.gz-dtb
    JOBS=2 scripts/setup_lineage20.sh                       # sources and lineage-20/patches
    scripts/build_camera_sensors.sh                         # descriptions of the two cameras
    scripts/build_lineage20.sh                              # system.img and boot.img
    scripts/build_lineage20.sh installclean                 # before a zip that others will install,
    scripts/build_lineage20.sh bacon                        # then the zip itself

`out/stock-system` (the unpacked stock system) and `out/stock-binder` (`scripts/build_stock_binder.sh`, needs the sources
of 14.1 and 18.1) are the same as for 18.1. `lineage-20/local_manifest.xml` leaves out what this phone does not use; more
simultaneous downloads than two are refused by the server.

The helpers of 18.1 also work here, with `LOS=20` in front: `check_sepolicy18.sh`, `flash18.sh`, `push18.sh`. The
warnings about test builds in [LINEAGE18.md](LINEAGE18.md) apply too.

## What is different from 18.1

[LINEAGE18.md](LINEAGE18.md), "How it works", describes the basis: the stock drivers see the libraries of Android 7 in a
linker namespace of their own. Android 13 still has the same layout for phones without a vendor partition. New are:

- **Camera** (`lineage-20/camera`): Android 12 removed the old camera interface. The stock driver contains the newer one
  (camera3), but ECHO never used it and did not describe the sensors for it. `sensors.cpp` does. The driver also has to
  load the `libcamera_metadata.so` of Android 13 instead of its own.
- **Audio**: Android 13 has no audio service older than 4.0. The service for 6.0 is used, with a switch
  (`ro.vendor.audio.legacy_nougat_abi`) for the function table of Android 7 (`hardware_interfaces.patch`,
  `hardware_libhardware.patch`).
- **Compositor**: the new one (Skia) paints only white on this graphics driver.
  `debug.renderengine.backend=gles` selects the older one.
- **Properties**: Android 13 refuses to set properties of the vendor that have no label, and hides them from the stock
  drivers. `property_contexts` gives MediaTek's names a label.
- **Kernel interfaces of 4.9**: USB functions through configfs, vibrator as an LED, headset as an input device. The stock
  display driver still gets its `/dev/sw_sync`, which it needs for video.
- **Old mistakes in the stock drivers**: Android 13 stops a program for some errors that Android 7 ignored, for example when
  the camera waits twice for the end of a thread. The linker treats the services with stock drivers like programs for
  Android 7 (`bionic.patch`).
- **Video decoder**: Android reads the first 32 formats of a decoder only. The one of this chip lists more, and H.264 High
  comes last, so most films went to the software decoder (`frameworks_av.patch`).
- **Video encoder**: it aborts when it is emptied before the end of a recording, which the new camera apps do. Android now
  empties it by a detour over the idle state (also `frameworks_av.patch`).
- **Bluetooth** (`packages_modules_Bluetooth.patch`): the new stack stops when a chip answers one of its questions with
  an error; this chip does not know all of them.
- **Wi-Fi**: the build does not find the variant of `lib_driver_cmd_echo` with control flow checks, so it is named in
  `BoardConfig.mk`. With the other one `wpa_supplicant` aborts.

## Speed

Pulling down the notifications and the quick settings used to stutter. Measured with simulated movements on the touch
panel, 58 % of the frames came in time, and only 20 % while the quick settings unfolded; now it is 86 % and 67 %. The
rest is computing time for drawing, spread over many places. Three changes:

- **Touch boost** (`drivers/misc/mediatek/performance/tchbst/kernel/ktch.c` in the 4.9 kernel): with nothing to do, the
  phone runs on one or two cores and the lowest GPU clock, and MediaTek's core control took cores away again in the middle
  of a movement. From a touch until one second after the last one, all cores are on and CPU and GPU run at their highest
  clock. Limits for heat and a low battery still win. `/sys/module/ktch/parameters/hold_ms` sets the time, 0 switches
  the boost off. A boost for the GPU was also lost when the GPU was switched off at that moment
  (`mtk_config_platform.c`).
- **Header of the quick settings** (`frameworks_base.patch`): its height followed the finger, so its whole layout was
  computed again for every frame. It now has the height of the unfolded state from the start.
- **Usage profile for the drawing library** (`frameworks_base.patch`, `external_skia.patch`, `lineage-20/device/pgo`):
  the compiler knows which parts of hwui and Skia are used often, which saves about 14 % of the computing time per frame.

To record the profile again, build `libhwui` with `ANDROID_PGO_INSTRUMENT=hwui`, add a call of
`__llvm_profile_write_file()` to it (for example in `RenderProxy::dumpGraphicsMemory`, which `dumpsys gfxinfo` runs), use
the phone with this library, and merge the `.profraw` files with `llvm-profdata merge`.

## Credits

The kernel and several ideas come from the ports of [ReMeizu](https://github.com/ReMeizu) to the Meizu M5c, which has the
same processor.

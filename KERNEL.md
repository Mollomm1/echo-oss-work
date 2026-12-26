# Open-source kernel for the ECHO Moon (V4701_FR1)

Linux 3.18.41 for Android 7.0. The base is the published source of the Homtom
HT17 Pro (same MT6737M platform); ECHO never released theirs. Missing drivers
come from Coolpad Note 3 and Moto E4 Plus sources, or were written from the
behaviour of the stock kernel (LCD panels, FT5436 touchscreen, cameras, flash).

## Build and try

    scripts/setup_kernel.sh                                # source + patches/kernel-*.patch
    python3 scripts/make_defconfig.py                      # after editing kernel.config
    scripts/kmake.sh kernel V4701_FR1_defconfig
    BASE=out/boot-noverity.img scripts/build_test.sh NAME  # build and boot, nothing is written

`build_test.sh` uses `fastboot boot`. If the kernel dies, the watchdog restarts
the installed system and the crash log is saved to `out/logs/`. The build uses
the Docker image from `docker/` and the GCC 4.9 from the TWRP source tree.

## Android 11

`patches/kernel-3-android-11.patch` adds what LineageOS 18.1 needs: the binder driver of newer kernels with its
three devices, the USB functions for adb and file transfer, namespaces and network options, two changes of the
shared storage (`sdcardfs`: file times, `unshared_obb`), and battery values in the units Android expects. The same
kernel still starts Android 7.

`patches/kernel-4-file-encryption.patch` turns on the encryption of ext4 and repairs it. The version in 3.18.41 is an
early one; most of the patch is taken from later kernels:

- names in an encrypted folder are looked up again when its key arrives or goes, also through `sdcardfs`
- writing no longer fails or hangs when memory is short
- long encrypted names no longer hide each other, and rules are only set by the owner of an empty folder
- entries that something else wrote into an encrypted folder are skipped, so the folder can still be listed

`patches/kernel-5-sleep.patch` lowers the consumption in standby from 94 to 11 mA. The Wi-Fi driver understands the
commands `SETSUSPENDMODE` and `RXFILTER-…` of Android and then keeps broadcasts away from the sleeping phone, and the
clock and the supply of a modem that is never started are switched off. More in [LINEAGE18.md](LINEAGE18.md), "Standby".

Neither was tried with Android 7.

## Install

`build_test.sh` leaves the image it booted in `out/test-twrp-osskernel.img`.
Once an image works from memory, flash it from fastboot mode:

    fastboot flash boot IMAGE
    fastboot flash boot out/boot-noverity.img    # back to the stock kernel

## Notes

The device tree is the stock one, decompiled. Drivers must use its `compatible`
names; it also has placeholder I2C addresses (touch, light sensor).

## State

| Part | State |
|---|---|
| Boot, display, screen off/on, encrypted /data (TEE), eMMC | works |
| Wi-Fi | connects |
| Battery gauge, USB charging | works, charger registers identical to stock |
| Light, proximity, accelerometer | detected, deliver data |
| Touch, speaker, microphone, Bluetooth, deep sleep | works |
| Rear camera (Hi-843S, autofocus) and front camera (SP2509), photo and video | works |
| Flash and torch | works |
| Headset | works |
| GPS | the receiver answers; not tried outdoors |
| USB OTG, microSD | not tested |
| Modem (SIM, calls, mobile data) | not supported |
| Fingerprint reader (Sunwave) | no source found |
| IR transmitter, touch firmware update | left out |

## Checking against the stock kernel
- `scripts/compare_kernels.py`: machine code, function by function
- `scripts/compare_data.py`: settings tables (speeds, voltages, registers)
- `scripts/compare_sensor.py`: camera drivers, both run in an emulator with the
  same calls; I2C traffic, delays and results must match
- `scripts/compare_power.py`: the same for camera power, flash LED and focus motor
- `scripts/kernel_health.sh` (TWRP), `scripts/android_health.sh` (Android)

The emulator scripts need `unicorn` (installed in `tools/venv`) and symbol lists
(`System.map` for our kernel, a `kallsyms` listing for the stock one). One
difference is intended: with blank calibration memory the stock Hi-843 driver
sets the colour gains to 0, ours keeps the defaults.

Stock Android picks camera drivers by their position in `kd_sensorlist.h`, so
that list must keep the order of the stock kernel. The stock kernel also knows
three sensors that this phone does not have; they have no driver here.

ECHO limits the CPU to 1092 MHz where the HT17 Pro table allows 1248 MHz at the
same voltage; the port follows ECHO.

## Linux 4.9

For Android 13 ([LINEAGE20.md](LINEAGE20.md)). The base is the port of [ReMeizu](https://github.com/ReMeizu) for the Meizu
M5c (Linux 4.9.188), which has the same processor.

    scripts/setup_kernel49.sh           # source + patches/kernel49-*
    export TREE=m5c-4.9
    scripts/kmake.sh k49 V4701_FR1_defconfig && scripts/kmake.sh k49 Image.gz-dtb
    scripts/save_kernel49.sh            # after changes: writes the patches again

`patches/kernel49-1-drivers-from-3.18.patch.xz` holds three drivers in the version the stock system expects: Mali r12p1,
Wi-Fi (gen2) and the secure world. `patches/kernel49-2-echo-moon.patch` is everything else: display, touch, cameras, flash,
light sensor, accelerometer, battery and charger of this phone, and the interfaces of the stock drivers.

LineageOS 18.1 also starts on it and served as the test system: display, Wi-Fi, Bluetooth, graphics, encryption, sensors,
sleep, charging, cameras, video and vibration worked.

Two options of the Meizu kernel must stay off here: `CONFIG_MTK_WDT_DIAG_HARD` and `FORGE_M5C_BOOTGUARD`. The first one
writes to a partition that holds the factory calibration on the ECHO Moon.

Linux 4.9 stops the kernel when a driver reads the memory of a program without the functions meant for it
(`CONFIG_ARM64_SW_TTBR0_PAN`), which 3.18 did not notice. The video encoder did that, and the phone restarted at each
recording. Corrected are the encoder, a setting of the idle states and a command of the Wi-Fi driver; others may be left.
A crash of this kind shows `Accessing user space memory outside uaccess.h routines` in `/proc/last_kmsg`.

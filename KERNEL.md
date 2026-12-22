# Open-source kernel for the ECHO Moon (V4701_FR1)

Linux 3.18.41 for Android 7.0. The base is the published source of the Homtom
HT17 Pro (same MT6737M platform); ECHO never released theirs. Missing drivers
come from Coolpad Note 3 and Moto E4 Plus sources, or were written from the
behaviour of the stock kernel (LCD panels, FT5436 touchscreen).

## Build and try

    scripts/setup_kernel.sh                                # source + patches/kernel-*.patch
    python3 scripts/make_defconfig.py                      # after editing kernel.config
    scripts/kmake.sh kernel V4701_FR1_defconfig
    BASE=out/boot-noverity.img scripts/build_test.sh NAME  # build and boot, nothing is written

`build_test.sh` uses `fastboot boot`. If the kernel dies, the watchdog restarts
the installed system and the crash log is saved to `out/logs/`. The build uses
the Docker image from `docker/` and the GCC 4.9 from the TWRP source tree.

The device tree is the stock one, decompiled. Drivers must use its `compatible`
names; it also has placeholder I2C addresses (touch, light sensor).

## State

| Part | State |
|---|---|
| Boot, display, screen off/on, encrypted /data (TEE), eMMC | works |
| Wi-Fi | connects |
| Battery gauge, USB charging | works, charger registers identical to stock |
| Light, proximity, accelerometer | detected, deliver data |
| Touch | driver loads; to be confirmed by hand |
| Modem, Bluetooth, sound, headset, GPS, USB OTG, microSD | not tested |
| Deep sleep on battery | not tested |
| Camera, flashlight | missing drivers |
| Fingerprint reader (Sunwave) | no source found |
| IR transmitter, touch firmware update | left out |

## Checking against the stock kernel
- `scripts/compare_kernels.py`: machine code, function by function
- `scripts/compare_data.py`: settings tables (speeds, voltages, registers)
- `scripts/kernel_health.sh` (TWRP), `scripts/android_health.sh` (Android)

ECHO limits the CPU to 1092 MHz where the HT17 Pro table allows 1248 MHz at the
same voltage; the port follows ECHO.

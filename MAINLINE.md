# Mainline Linux and Mobian for the ECHO Moon (V4701_FR1)

Linux 7.3.11 (LTS) with Mobian (Debian trixie, Phosh) as the only system on the phone. No Android kernel, no Android
userspace; from the stock system only the four firmware files of the Wi-Fi chip are used.

## State

First installed on 2026-12-23. This is an experiment, not a phone for daily use.

| Part | State |
|---|---|
| Boot from the internal storage (15 s, plus 10 s in the bootloader), display, touch, buttons, rotation | work |
| GPU (Mali-T720, Panfrost) | works; the compositor draws with it, most programs draw with the processor |
| Internal storage (HS200) | works, about 140 MB/s |
| USB network to a computer, SSH, serial console | work |
| All four processor cores, speed changes with the load | work |
| Wi-Fi | finds networks; nobody has logged in to one yet. Appears about 30 s after the start |
| Bluetooth | the controller starts; no device was connected yet |
| Battery and charging | work, but the charge shown is far too high: 39 % when TWRP showed 11 % |
| Accelerometer, light sensor | work |
| Forced restart (hold POWER for about 10 s), restart when the system hangs | work |
| Torch, vibration, switching off | not tried by hand |
| Sound (speaker, microphone, headset, Bluetooth) | **missing** |
| Standby | **switched off**, the battery empties with the screen off too |
| Cameras, GPS, fingerprint reader | no drivers |
| Modem (SIM, calls, mobile data) | not supported |
| microSD, USB OTG | not tested |
| Encryption of the data | **none** |

## Install

Deletes Android and everything on the phone. TWRP stays in `recovery` and is the way back. Make a backup first
([RESTORE.md](RESTORE.md)).

1. Start TWRP, connect USB. The battery needs 10 %.
2. `mainline/install.sh --delete-android`

It writes the image to `userdata`, compares it, empties `system`, starts Mobian once from memory, and only if that
works writes `boot`. Mobian uses `userdata` and `system` together as one file system of 13.8 GB. In TWRP both now look
damaged. That is normal; do not let TWRP format or repair them.

The login is `mobian` with the PIN `1234`: change it. There are no automatic update checks, open "Software" or use
`sudo apt update && sudo apt upgrade`. The kernel is not a package, so it is not updated that way.

Back to Android: TWRP > Wipe > Format Data, restart TWRP, install the LineageOS zip.

## Build

Needs clang/lld 18, `mmdebstrap`, `qemu-user` for aarch64, and about 25 GB.

    mainline/setup.sh                              # kernel source and patches
    mainline/build.sh                              # kernel and modules
    mainline/tools/build.sh DEBIAN                 # dmjoin, for the start system
    mainline/images.sh                             # boot images
    mainline/mobian-packages.sh out/mobian/packages.tar
    mainline/build-phoc.sh deps; mainline/build-phoc.sh deb
    SSH_KEY=out/mobian/dev-key.pub NVRAM=out/mobian/nvram \
        mainline/mobian-image.sh out/mobian/packages.tar out/mobian/mobian.img

- `DEBIAN` is a folder with an arm64 Debian that has gcc; `build-phoc.sh` takes one from `$ROOT`.
- `out/mainline-busybox` is the program of Debian's `busybox-static` for arm64. `tools/rebootto.c` says how it is
  compiled; it belongs in `out/mainline-extra/bin`.
- The stock system must be unpacked into `out/stock-system` (Wi-Fi firmware).
- `out/mobian/nvram` holds `WIFI`, `WIFI_CUSTOM` and `BT_Addr` from `/APCFG/APRDEB` of the phone's `nvdata` partition.
- `SSH_KEY` makes an image for development: this key may log in over USB and `sudo` asks for no password.

**Never share an image made with `NVRAM` or `SSH_KEY`**: it holds the addresses of the phone, or an open door.

## Test

    mainline/test.sh IMAGE NAME      # start an image from memory, nothing is written
    mainline/mobian-usb.sh           # Mobian from memory, with its disk on the computer
    mainline/mssh COMMAND            # run a command in the running Mobian
    mainline/run.py COMMAND          # the same in the start system
    mainline/klog.py FILE SECONDS    # copy the live kernel log of the start system

`echo.debug=1` on the command line of an image makes the start system offer its log and a shell, and wait for the file
`/tmp/go` before it starts Mobian.

## What the bootloader does

- **It cuts the command line of the installed boot image after 99 characters**, but not the one of `fastboot boot`. The
  first installation lost `echo.root` and `regulator_ignore_unused` this way: Mobian was not found, and after 30
  seconds Linux switched off supplies that the phone needs. Options that never change are therefore in `bootargs` of the
  phone's device tree, and `mkboot.py` refuses longer lines.
- `fastboot boot` passes the device tree of the *installed* image. The kernel brings its own
  (`CONFIG_ARM64_BUILTIN_DTB`) and takes only the command line and the place of the ramdisk from the bootloader.
- Its menu entry "Recovery" leaves an order in the partition `para` that starts TWRP every time, also after
  `adb reboot`. `install.sh` clears it.
- `fastboot flash userdata` lost the connection at the end of the 7 GB image. The battery was at 2 %, and the bootloader
  had been busy with the empty end of the image for minutes; either may be the reason. `flash-twrp.sh` avoids both.

## Kernel

`patches/mainline-1-mt6735.mbox` is the work of the
[mt6735-mainline](https://gitlab.com/mt6735-mainline/linux) project (Yassine Oudjana, Cristian Cozzolino and others) and
of [Sonya Sireneva](https://gitlab.com/sleirsgoevy/mt6735-linux), moved to 7.3.11. The driver of the MT6625L (Wi-Fi,
Bluetooth) comes from [frank-w](https://github.com/frank-w/BPI-Router-Linux) and is fetched by `setup.sh`.
`patches/mainline-2-echo-moon.patch` adds the phone:

- the device tree, the LCD panel (HX8394F), battery gauge, charger, thermal sensor, and speeds of the processor
- start of the other three cores (`smp_mt6735.c`)
- eMMC: the MT6735M needs its own entry in `mtk-sd.c`. With the one of similar chips, HS200 stalled or reported checksum errors
- the MT6735 in the MT6625L driver
- a kernel log that survives a crash from the first moment (`earlycon=ramoops`)

Not ready for upstream: marks for debugging in `head.S`, addresses of this phone in common code, and
`clk/pd/regulator_ignore_unused` instead of a complete description of the supplies.

## Speed

Measured on the phone.

| | |
|---|---|
| Small programs, first start / again | 2.0-2.4 s / 1.6-2.0 s |
| Firefox, first start / again | 14 s / 11 s |
| App overview | 50 frames/s |
| Pulling down the top panel | 28 frames/s with Mobian's `phoc`, 35 with ours |

`mobian/patches/phoc-skip-hidden.patch` changes the compositor. It leaves out what is hidden behind opaque surfaces, and
clears the screen before drawing all of it, so the GPU does not read the old picture back. Pulling down the panel then
takes 14.8 ms of GPU time per frame instead of 24.2. `tools/uibench.py` measures this on the unlocked phone. The GPU
runs at 450 MHz, the maximum in the stock system.

GTK 4 programs draw with the processor (`GSK_RENDERER=cairo`), because it is the fastest way here. A list with cards:

| Renderer | frames/s |
|---|---|
| cairo | 11.7 |
| `ngl` on the GPU, with `MESA_GLES_VERSION_OVERRIDE=3.0` | 10.5 |
| the old GL renderer for OpenGL ES 2, in a patched GTK | 14.1 |
| the same without blurred shadows | 17.8 |
| **cairo without blurred shadows** (`gtk-4.0/gtk.css`) | **20-22** |

Firefox draws with the processor too: on the GPU it was slower (10 instead of 14 frames/s) and made the GPU hang.

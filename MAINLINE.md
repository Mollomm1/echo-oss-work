# Mainline Linux and Mobian for the ECHO Moon (V4701_FR1)

Linux 7.3.11 (LTS) with Mobian (Debian trixie, Phosh) as the only system on the phone. No Android kernel, no Android
userspace; from the stock system only the four firmware files of the Wi-Fi chip are used.

## State

First installed on 2026-12-23. This is an experiment, not a phone for daily use.

| Part | State |
|---|---|
| Boot from the internal storage (15 s, plus 10 s in the bootloader), display, touch, buttons, rotation | work |
| GPU (Mali-T720, Panfrost) | works; the compositor and the web browser use it, most programs draw with the processor |
| Internal storage (HS200) | works, about 140 MB/s |
| USB network to a computer, SSH, serial console | work |
| All four processor cores, speed changes with the load | work |
| Wi-Fi | works, about 5 MB/s, with the phone's own address. Appears about 30 s after the start |
| Bluetooth | the controller starts; no device was connected yet |
| Battery and charging | work: level, voltage, current, temperature. Charges to 4.40 V like Android |
| Accelerometer, light sensor | work |
| Forced restart (hold POWER for about 10 s), restart when the system hangs | work |
| Torch, vibration, switching off | not tried by hand |
| Sound output | works, confirmed by ear |
| Microphone, change to the headphones when one is plugged in | work in measurements |
| Headset microphone | implemented, not tried |
| Headset buttons, sound over Bluetooth | missing / not tried |
| Standby | **switched off**, the battery empties with the screen off too |
| Cameras, GPS, fingerprint reader | no drivers |
| Modem (SIM, calls, mobile data) | not supported |
| microSD, USB OTG | not tested |
| Encryption of the data | **none** |

## Install

Deletes Android and everything on the phone. TWRP stays in `recovery` and is the way back. Make a backup first
([RESTORE.md](RESTORE.md)).

With the archive from the releases, on a computer with Linux and `adb`:

1. Start TWRP, connect USB, charge the battery to 30 %.
2. `tar -xf mobian-VERSION-V4701_FR1.tar.xz`, then `./install.sh --delete-everything` in the new folder.

It writes the image to `userdata` and compares it, empties the start of `system`, and writes `boot`.

With an image for development (made with `SSH_KEY`): `mainline/install.sh --delete-android`. It starts Mobian once from
memory, and only if that works writes `boot`.

Mobian uses `userdata` and `system` together as one file system of 13.8 GB. In TWRP both now look damaged. That is
normal; do not let TWRP format or repair them.

The login is `mobian` with the PIN `1234`: change it in the terminal with `sudo passwd mobian`. There are no automatic
update checks, open "Software" or use `sudo apt update && sudo apt upgrade`. The kernel is not a package, so it is not
updated that way.

Back to Android: TWRP > Wipe > Format Data, restart TWRP, install the LineageOS zip.

## Build

Needs clang/lld 18, `mmdebstrap`, `qemu-user` for aarch64, and about 25 GB.

    mainline/setup.sh                              # kernel source and patches
    mainline/build.sh                              # kernel and modules
    mainline/tools/build.sh DEBIAN                 # dmjoin, for the start system
    mainline/images.sh                             # boot images
    mainline/mobian-packages.sh out/mobian/packages.tar
    mainline/build-phoc.sh deps; mainline/build-phoc.sh deb
    mainline/build-gtk.sh deps; mainline/build-gtk.sh deb
    SSH_KEY=out/mobian/dev-key.pub NVRAM=out/mobian/nvram \
        mainline/mobian-image.sh out/mobian/packages.tar out/mobian/mobian.img

- `DEBIAN` is a folder with an arm64 Debian that has gcc; `build-phoc.sh` and `build-gtk.sh` take one from `$ROOT`.
- `out/mainline-busybox` is the program of Debian's `busybox-static` for arm64. `tools/rebootto.c` says how it is
  compiled; it belongs in `out/mainline-extra/bin`.
- The stock system must be unpacked into `out/stock-system` (Wi-Fi firmware).
- `out/mobian/nvram` holds `WIFI`, `WIFI_CUSTOM` and `BT_Addr` from `/APCFG/APRDEB` of the phone's `nvdata` partition.
  Without `NVRAM`, `moon-nvram.service` reads this phone's own Wi-Fi address and calibration at every start.
- `SSH_KEY` makes an image for development: this key may log in over USB and `sudo` asks for no password.

**Never share an image made with `NVRAM` or `SSH_KEY`**: it holds the addresses of the phone, or an open door.
`mainline/release.sh out/release/packages.tar` builds one without them, looks for private data and packs it with the
installer (`install-release.sh`).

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

- the device tree, the LCD panel (HX8394F), battery gauge, charger, sound, thermal sensor, and speeds of the processor
- start of the other three cores (`smp_mt6735.c`)
- eMMC: the MT6735M needs its own entry in `mtk-sd.c`. With the one of similar chips, HS200 stalled or reported checksum errors
- the MT6735 in the MT6625L driver. It reads the calibration through the firmware loader: since Linux 7.0, kernel threads
  can not open files of the running system, and the driver silently made up a new address at every start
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
| cairo without blurred shadows (`gtk-4.0/gtk.css`) | 20-22 |
| **the same on all four cores** (`mobian/patches/gtk4-cairo-threads.patch`) | **44** |

The patch cuts the frame into strips that the cores draw at the same time. The pictures of ten programs were compared
with the ones of the original GTK. `GSK_CAIRO_THREADS=1` switches it off. An update of GTK by Debian replaces the
patched library, and programs are slower again.

**Epiphany** (web browser): `/usr/local/bin/epiphany` starts it with `GSK_RENDERER=ngl` and
`WEBKIT_SKIA_ENABLE_CPU_RENDERING=1`. The processor then draws the page, and the GPU moves it on the screen.
Without OpenGL in GTK, WebKit drew the whole page again for every frame:

| | before | now |
|---|---|---|
| Scrolling a news feed | 6 frames/s | 57-59 |
| Scrolling an article | 45 frames/s | 57-59 |
| Loading a long article | 7.3 s | 4.7 s |

The faster loading comes from `fonts/conf.d/05-moon-fewer-fonts.conf`. Every new process looks through the list of all
fonts, and Mobian brings 2,700. The file hides the thin, black and condensed versions of the Noto fonts; 577 remain,
with regular and bold for every script. The speed of JavaScript is that of the processor and did not change.

Firefox draws with the processor too: on the GPU it was slower (10 instead of 14 frames/s) and made the GPU hang.

## Sound

The driver for the sound unit of the MT6735 (`sound/soc/mediatek/mt6735`) and the one for the codec in the PMIC
(`sound/soc/codecs/mt6328.c`) are new. The files for ALSA's use case manager in
`mobian/files/usr/share/alsa/ucm2/MediaTek/mt6735-mt6328` tell PipeWire about the outputs and microphones.

- The gains are Android's: speaker 8 dB, headphones 0 dB, microphone 18 dB. PipeWire sets the volume.
- One stereo converter feeds the speaker and the headphones. The speaker is connected to the left channel only, so the
  chip mixes both channels for it.
- A plug is detected by a pin (GPIO6); then PipeWire changes to the headphones and back, each with its own volume. The
  PMIC finds out whether the plug has a microphone.

It was developed without making a sound, on purpose: tones through PipeWire came back complete over loops
inside of the chips, also with all cores busy. The voltage at the headphone output was measured with the ADC of the PMIC
and follows the signal up to the full level. Playing music came last, and works.

## Battery

`drivers/power/supply/mt6328-battery.c` counts the charge with the counter of the PMIC, and corrects it slowly with the
open circuit voltage. The level is kept in the clock (RTC) while the phone is off.

- Charging goes to 4.40 V, as in the stock system; the curve of the battery ends there. The usual 4.20 V are
  only about 80 % of it.
- The driver decides when the battery is full: the charger measures the current of the whole phone and would never
  stop. It ends at 100 mA, and starts again at 4.30 V, about 93 %. Meanwhile the phone runs from the battery.
- Below 0 and above 50 degrees, the driver switches the charger off.
- `echo inhibit-charge > /sys/class/power_supply/mt6328-battery/charge_behaviour` stops charging, `auto` allows it.
- A USB port gives 500 mA; up to 400 of them reach the battery when the phone idles with the screen off.
- TWRP is no reference: it shows the level that Android or Mobian stored last and does not measure.

Measured on a used battery, over a charge from 72 to 100 % and an hour of discharge: the internal resistance is 0.5 Ohm.
In a second charge, the level from the voltage and the counted one then differed by 1-2 %, for some minutes by 3 %. Below
70 % nothing was measured. With the screen off and nothing to do, the phone takes 150 mA: without standby, the battery
lasts about 12 hours.

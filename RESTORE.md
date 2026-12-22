# Restoring the stock OS (ECHO Moon, V4701_FR1)

The dumps live in `backup/stock/` (not in git: they hold the IMEI, calibration
and user data of **one specific phone**; never flash them on another one).
Check them first: `cd backup/stock && sha256sum -c SHA256SUMS`

Flashing `boot` and `recovery` with fastboot is known to work (that is how TWRP
was installed). The mtkclient write commands are untested on this phone.

## Phone still reaches fastboot
If Android stops starting because of a bad `boot`, put the current one back:

    fastboot flash boot out/boot-noverity.img

Fully back to stock (also removes TWRP):

    fastboot flash boot backup/stock/boot.bin
    fastboot flash recovery backup/stock/recovery.bin

The stock `boot.bin` checks `/system` with dm-verity. If `/system` was ever
changed (swiping "Allow Modifications" in TWRP is enough), restore `system.bin`
as well, with mtkclient (below), or Android will probably not start.

## From LineageOS back to stock
LineageOS replaces `system` and `boot` and needs an erased `/data`. Restore `boot`, `system`, `userdata`
and `metadata` together (mtkclient, below; not tried yet). To start with empty data instead, restore `boot`
and `system` and use Wipe > Format Data in TWRP.

## Phone does not boot at all
Secure boot, SLA and DAA are off, so mtkclient works from the preloader, and
from the boot ROM (hold the volume keys while plugging in) if that is gone.
Start the command with the phone powered off, then plug it in. Charge the
battery first: the phone dropped off USB at about 10 %.

    cd tools/mtkclient
    M="../venv/bin/python mtk.py"; B=../../backup/stock
    $M w boot,recovery,lk $B/boot.bin,$B/recovery.bin,$B/lk.bin
    $M w system $B/system.bin
    $M reset

- `userdata` is encrypted with a key held by this phone's TEE. Restore
  `userdata` and `metadata` together, or wipe the data instead.
- `nvram`, `nvdata`, `protect1`, `protect2`: IMEI and radio calibration. Only
  restore them if they were lost.
- Preloader, only if it was overwritten:
  `$M wf $B/emmc_boot0.bin --parttype boot1`. A bad write here leaves only
  boot ROM mode.
- Partition table: `flash_head.bin` (offset 0) and `flash_tail.bin`
  (offset 0x3ab780000).

## TWRP and the stock system
- `out/twrp-V4701_FR1.img` goes in `recovery`, `out/boot-noverity.img` in
  `boot`. The latter is made by `scripts/make_noverity_boot.py` from the stock
  boot image: same kernel, `verify` removed from the `/system` line of
  `fstab.mt6735`, so `/system` can be modified.
- `/system/bin/install-recovery.sh` rebuilds the stock recovery only from a
  `boot` with the original SHA-1. Any changed boot image keeps TWRP; the stock
  `boot.bin` makes Android replace it at the next start.
- `out/boot-keep-twrp.img` (used before) keeps TWRP but still has verity on. Do
  not flash it once `/system` was modified.
- `/system` has only about 100 MB free.

#!/bin/bash
# Build a Mobian image that may be shared, and pack it with the installer.
# usage: mainline/release.sh <packages.tar> [version, default: today]
# Our own packages (build-phoc.sh, build-gtk.sh) must be in "debs" next to packages.tar.
set -eo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); tar=$(realpath "$1"); D=$(dirname "$tar"); V=${2:-$(date +%Y%m%d)}
die() { echo "$*" >&2; exit 1; }
[ "$(dirname "$tar")" != "$R/out/mobian" ] || die "use another directory than the one with the private images"
# no key, and no addresses of the phone on this desk
unset SSH_KEY NVRAM TIMEZONE   # MODULES= and FIRMWARE= are for mobian-image.sh
"$R/mainline/mobian-image.sh" "$tar" "$D/mobian.img"

echo "== looking for private data"
ls_() { debugfs -R "ls -p $1" "$D/mobian.img" 2>/dev/null | cut -d/ -f6 | grep -vxE '\.|\.\.|' || true; }
cat_() { debugfs -R "cat $1" "$D/mobian.img" 2>/dev/null; }
F=/usr/lib/firmware/mediatek/mt6735
debugfs -R "stat $F/nvram" "$D/mobian.img" 2>/dev/null | grep -q 'Fast link dest: "/run/moon-nvram"' || die "calibration of a phone in the image"
[ -z "$(ls_ /home/mobian/.ssh)$(ls_ /root/.ssh)" ] || die "SSH key in the image"
ls_ /etc/ssh | grep -q ssh_host_ && die "host key in the image"
ls_ /etc/sudoers.d | grep -q development && die "sudo without password in the image"
ls_ /etc/systemd/system/multi-user.target.wants | grep -qx ssh.service && die "SSH is on"
[ -z "$(cat_ /etc/machine-id)" ] || die "machine-id in the image"
[ -z "$(ls_ /etc/NetworkManager/system-connections)" ] || die "Wi-Fi password in the image"
if [ -d "$R/out/mobian/nvram" ]; then
	python3 -I - "$D/mobian.img" "$R/out/mainline-boot.img" "$R/out/mobian/nvram" <<'P' || die "an address of this phone is in the image"
import sys, os, mmap
nv = sys.argv[3]
wifi = open(nv + '/WIFI', 'rb').read(); bt = open(nv + '/BT_Addr', 'rb').read()
keys = {wifi[4:10], wifi[:64], bt[:6]} - {b'\0' * 6}
bad = 0
for f in sys.argv[1:3]:
    with open(f, 'rb') as h, mmap.mmap(h.fileno(), 0, access=mmap.ACCESS_READ) as m:
        bad += sum(m.find(k) >= 0 for k in keys)
sys.exit(bad > 0)
P
fi

echo "== packing"
N=mobian-$V-V4701_FR1; T=$D/$N; rm -rf "$T"; mkdir -p "$T"
ln "$D/mobian.img" "$T/mobian.img"; cp "$R/out/mainline-boot.img" "$T/boot.img"
install -m755 "$R/mainline/install-release.sh" "$T/install.sh"; install -m755 "$R/mainline/flash-twrp.sh" "$T/"
(cd "$T" && md5sum mobian.img boot.img > MD5SUMS)
tar -C "$D" --owner=0 --group=0 --numeric-owner -S -cf - "$N" | xz -6 -T12 --memlimit-compress=4GiB > "$D/$N.tar.xz"
rm -rf "$T"
(cd "$D" && sha256sum "$N.tar.xz" > "$N.tar.xz.sha256")
ls -l "$D/$N".*

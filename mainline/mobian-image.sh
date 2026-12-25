#!/bin/bash
# Turn the packages from mobian-packages.sh into a root file system image for
# the ECHO Moon.
#
# usage: mobian-image.sh <packages.tar> <output.img> [size, default 7G]
#   SSH_KEY=file    public key that may log in as mobian over USB
#   NVRAM=dir       Wi-Fi/Bluetooth calibration of this very phone (WIFI,
#                   BT_Addr). It holds the phone's addresses: images made with
#                   it are private. Without it, the phone reads its own from
#                   the partition "nvdata" at every start.
#   FIRMWARE=dir    vendor/firmware of the stock system
#   TIMEZONE=name   such as Europe/Paris (default: UTC)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); top=$(dirname "$here")
if [ "${1:-}" != --inside ]; then
	export SSH_KEY=${SSH_KEY:+$(realpath "$SSH_KEY")} NVRAM=${NVRAM:+$(realpath "$NVRAM")}
	export FIRMWARE=$(realpath "${FIRMWARE:-$top/out/stock-system/vendor/firmware}")
	export MODULES=$(realpath "${MODULES:-$top/out/mainline/modroot}")
	exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child \
		"$here/$(basename "$0")" --inside "$(realpath "$1")" "$(realpath -m "$2")" "${3:-7G}"
fi
shift; tar=$1; img=$2; size=$3
root=$(dirname "$img")/root
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
unset TMPDIR

rm -rf "$root"; mkdir -p "$root"
# the kernel makes the device files
tar -C "$root" --xattrs --xattrs-include='*' --numeric-owner --exclude='./dev/*' -xf "$tar"
mount -t proc proc "$root/proc"
in_root() { chroot "$root" "$@"; }

# Package sources
rm -f "$root"/etc/apt/sources.list.d/*.list "$root/etc/apt/sources.list"
cat > "$root/etc/apt/sources.list.d/debian.sources" <<EOS
Types: deb
URIs: https://deb.debian.org/debian
Suites: trixie trixie-updates
Components: main non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.pgp

Types: deb
URIs: https://security.debian.org/debian-security
Suites: trixie-security
Components: main non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.pgp
EOS
[ -e "$root/etc/apt/sources.list.d/mobian.sources" ] &&
	sed -i 's/^Suites:.*/Suites: trixie trixie-updates/; s/^Components:.*/Components: main non-free-firmware/' \
		"$root/etc/apt/sources.list.d/mobian.sources"

[ -n "${TIMEZONE:-}" ] && ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$root/etc/localtime"

# User (same as in Mobian's own images: mobian / 1234)
echo moon > "$root/etc/hostname"
printf '127.0.0.1\tlocalhost\n127.0.1.1\tmoon\n::1\tlocalhost ip6-localhost ip6-loopback\n' > "$root/etc/hosts"
if ! grep -q '^mobian:' "$root/etc/passwd"; then
	in_root adduser --gecos mobian --disabled-password --shell /bin/bash mobian >/dev/null
	echo mobian:1234 | in_root chpasswd
fi
for g in sudo bluetooth plugdev video render input audio netdev feedbackd; do
	grep -q "^$g:" "$root/etc/group" && in_root adduser mobian $g >/dev/null
done

# Files of this phone
cp -a --no-preserve=ownership "$here/mobian/files/." "$root/"
in_root glib-compile-schemas /usr/share/glib-2.0/schemas
# our own packages (build-phoc.sh, build-gtk.sh)
for deb in "$(dirname "$img")"/debs/*.deb; do
	[ -e "$deb" ] || continue
	cp "$deb" "$root/tmp/own.deb"; in_root dpkg -i /tmp/own.deb; rm "$root/tmp/own.deb"
done
# the settings in /etc/skel also for the user that exists already
cp -r "$here/mobian/files/etc/skel/." "$root/home/mobian/"
in_root chown -R mobian:mobian /home/mobian
install -d "$root/usr/lib/firmware/mediatek/mt6735"
for f in ROMv2_lm_patch_1_0_hdr.bin ROMv2_lm_patch_1_1_hdr.bin WIFI_RAM_CODE_6735 WMT_SOC.cfg; do
	install -m644 "$FIRMWARE/$f" "$root/usr/lib/firmware/mediatek/mt6735/"
done
if [ -n "${NVRAM:-}" ]; then
	install -d "$root/usr/lib/firmware/mediatek/mt6735/nvram"
	install -m600 "$NVRAM"/* "$root/usr/lib/firmware/mediatek/mt6735/nvram/"
else
	# moon-nvram.service gets them from the phone at every start
	ln -s /run/moon-nvram "$root/usr/lib/firmware/mediatek/mt6735/nvram"
fi
rm -rf "$root/usr/lib/modules"; mkdir -p "$root/usr/lib/modules"
cp -r "$MODULES"/lib/modules/* "$root/usr/lib/modules/"
rm -f "$root"/usr/lib/modules/*/build
chmod -R go-w "$root/usr/lib/modules"

# "growfs": the file system takes all the space of its partitions at the first start
cat > "$root/etc/fstab" <<EOS
LABEL=mobian	/	ext4	noatime,x-systemd.growfs	0	1
EOS

# Services
in_root systemctl -q mask systemd-firstboot.service systemd-repart.service \
	sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
in_root systemctl -q disable getty@.service
in_root systemctl -q enable systemd-networkd.service
in_root systemctl -q disable systemd-networkd-wait-online.service || true
# the modem is not supported
in_root systemctl -q disable ModemManager.service || true
in_root plymouth-set-default-theme mobian || true
if [ -n "${SSH_KEY:-}" ]; then
	install -d -m700 "$root/home/mobian/.ssh"
	install -m600 "$SSH_KEY" "$root/home/mobian/.ssh/authorized_keys"
	in_root chown -R mobian:mobian /home/mobian/.ssh
	in_root systemctl -q enable ssh.service
	# everybody knows the password of a fresh installation
	echo 'PasswordAuthentication no' > "$root/etc/ssh/sshd_config.d/10-keys-only.conf"
	echo 'mobian ALL=(ALL) NOPASSWD: ALL' > "$root/etc/sudoers.d/90-development"
	chmod 440 "$root/etc/sudoers.d/90-development"
else
	in_root systemctl -q disable ssh.service || true
fi
rm -f "$root"/etc/ssh/ssh_host_*; : > "$root/etc/machine-id"
rm -rf "$root"/var/cache/apt/archives/*.deb "$root"/var/lib/apt/lists/* "$root/tmp/"* "$root/var/log/journal"

# The font lists of the packages count as outdated, because the archive rounds
# the times of the directories. Without this the first program makes new ones.
in_root fc-cache -sf

# all caches are up to date: without this the first start runs ldconfig and others
in_root ldconfig
touch "$root/usr" "$root/etc/.updated" "$root/var/.updated"

umount "$root/proc"
rm -f "$img"
mke2fs -q -t ext4 -L mobian -m 1 -E lazy_itable_init=1 -d "$root" "$img" "$size"
du -sh "$root"; ls -ls "$img"

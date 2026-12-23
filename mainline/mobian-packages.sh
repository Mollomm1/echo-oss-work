#!/bin/bash
# Download and install the packages of Mobian (Debian trixie, Phosh) into a
# tar file. Same packages as Mobian's own recipe for its Phosh images
# (https://salsa.debian.org/Mobian-team/mobian-recipes), without
# systemd-repart: nothing may change the partitions of this phone.
#
# usage: mobian-packages.sh <output.tar>
# needs: mmdebstrap, qemu-user binfmt for aarch64, and the archive keys in
# out/mobian/keys (debian.pgp from debian-archive-keyring, mobian.gpg from
# https://repo.mobian.org/mobian.gpg)
set -euo pipefail
top=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "$1")
keys=$top/out/mobian/keys
suite=trixie

packages=(
	mobian-base openssh-server vim
	mobian-phosh firefox-esr gnome-sound-recorder loupe powersupply-gtk
	webext-ublock-origin-firefox
)

# The packages are unpacked by a sub-user of this account, who can't look
# into a private home directory.
export TMPDIR=${MOBIAN_TMPDIR:-/var/tmp}
hooks=$(mktemp -d)
trap 'rm -rf "$hooks"' EXIT
chmod 755 "$hooks"
cp "$keys/debian.pgp" "$keys/mobian.gpg" "$hooks/"
chmod 644 "$hooks"/*
cat > "$hooks/priority" <<'EOP'
Package: *
Pin: release o=Mobian
Pin-Priority: 700
EOP

mmdebstrap --mode=unshare --architectures=arm64 --variant=minbase \
	--aptopt='Apt::Install-Recommends "true"' \
	--setup-hook='mkdir -p "$1/etc/apt/preferences.d"' \
	--setup-hook="copy-in $hooks/priority /tmp" \
	--setup-hook='mv "$1/tmp/priority" "$1/etc/apt/preferences.d/00-mobian-priority"' \
	--include="$(IFS=,; echo "${packages[*]}")" \
	"$suite" "$out" - <<EOF2
deb [signed-by=$hooks/debian.pgp] https://deb.debian.org/debian $suite main non-free-firmware
deb [signed-by=$hooks/debian.pgp] https://deb.debian.org/debian $suite-updates main non-free-firmware
deb [signed-by=$hooks/debian.pgp] https://security.debian.org/debian-security $suite-security main non-free-firmware
deb [signed-by=$hooks/mobian.gpg] https://repo.mobian.org $suite main non-free-firmware
deb [signed-by=$hooks/mobian.gpg] https://repo.mobian.org $suite-updates main non-free-firmware
EOF2

#!/bin/bash
# Pack the test system. usage: mainline/mkinitramfs.sh <busybox (static arm64)> <output> [extra directory]
set -e
R=$(cd "$(dirname "$0")" && pwd); B=$1; OUT=$(realpath -m "$2"); X=$3
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"; install -m755 "$B" "$T/bin/busybox"; install -m755 "$R/initramfs/init" "$T/init"
[ -n "$X" ] && cp -a "$X/." "$T/"
( cd "$T"; find . | sort | cpio -o -H newc -R 0:0 --quiet | gzip -9n ) > "$OUT"
ls -l "$OUT"

#!/bin/bash
# Build the small tools of the start system (static arm64) into out/mainline-extra/bin.
# usage: tools/build.sh <folder with an arm64 Debian that has gcc>
set -e
R=$(cd "$(dirname "$0")/../.." && pwd); C=$(realpath "$1"); mkdir -p "$R/out/mainline-extra/bin"
for t in dmjoin; do
	unshare --map-auto --map-root-user chroot "$C" sh -c 'PATH=/usr/bin:/bin; cat > /tmp/t.c; gcc -Os -static -s -Wall -o /tmp/t /tmp/t.c >&2 && cat /tmp/t; rm -f /tmp/t /tmp/t.c' \
		< "$R/mainline/tools/$t.c" > "$R/out/mainline-extra/bin/$t"
	chmod 755 "$R/out/mainline-extra/bin/$t"
done
ls -l "$R/out/mainline-extra/bin"

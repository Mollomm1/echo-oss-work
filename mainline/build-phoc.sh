#!/bin/bash
# Build Debian's phoc (the compositor of Phosh) with our patches as an arm64
# package, emulated. Result: out/mobian/debs, where mobian-image.sh takes it from.
#
# usage: mainline/build-phoc.sh deps    install the build dependencies, once
#        mainline/build-phoc.sh deb     build the package (4 minutes)
# needs: qemu-user binfmt for aarch64, and in $ROOT an arm64 Debian trixie with
#        build-essential and deb-src entries (mmdebstrap --variant=buildd)
set -euo pipefail
top=$(cd "$(dirname "$0")/.." && pwd); cd "$top/out/mobian"; r=$(realpath "${ROOT:-$top/out/gtk/build/root}"); export ROOT=$r
if [ "${2:-}" != --inside ]; then exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child "$top/mainline/build-phoc.sh" "$1" --inside; fi
export PATH=/usr/sbin:/usr/bin:/sbin:/bin; mount -t proc proc "$r/proc"; mount --rbind /dev "$r/dev"
cat /etc/resolv.conf > "$r/etc/resolv.conf" 2>/dev/null || true
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS="nocheck nodoc parallel=12" DEB_BUILD_PROFILES="nocheck nodoc"
case $1 in
deps) chroot "$r" sh -c 'apt-get update -q && apt-get -y -q --no-install-recommends build-dep -Pnocheck,nodoc phoc && apt-get -y -q --no-install-recommends install python3-docutils desktop-file-utils && mkdir -p /src/phoc && cd /src/phoc && apt-get source -q phoc && ls' ;;
deb) mkdir -p debs; rm -f "$r"/src/phoc/*.deb "$r"/src/phoc/*.patch; cp "$top"/mainline/mobian/patches/phoc-*.patch "$r/src/phoc/"
  chroot "$r" sh -ec 'cd /src/phoc; rm -rf phoc-0.46.0; dpkg-source -x phoc_*.dsc phoc-0.46.0 >/dev/null; cd phoc-0.46.0
    mkdir -p debian/patches; for p in ../*.patch; do cp $p debian/patches/; basename $p >> debian/patches/series; patch -p1 < $p; done
    v=$(dpkg-parsechangelog -S Version); { printf "phoc (%s+moon1) trixie; urgency=medium\n\n  * Do not draw what is hidden behind opaque surfaces\n\n -- ECHO Moon port <moon@localhost>  %s\n\n" "$v" "$(date -R)"; cat debian/changelog; } > /tmp/c; cat /tmp/c > debian/changelog
    dpkg-buildpackage -b -uc -us -nc -d'; cp "$r"/src/phoc/phoc_*.deb debs/; ls -la debs ;;
esac

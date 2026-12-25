#!/bin/bash
# Build GTK 4 with our patches as an arm64 package, emulated. Only the library
# is compiled, everything else in the package comes from Debian's own one.
# Result: out/mobian/debs, where mobian-image.sh takes it from.
#
# usage: mainline/build-gtk.sh deps    install the build dependencies, once
#        mainline/build-gtk.sh deb     build the package (25 minutes)
# needs: the same as build-phoc.sh, and may use the same $ROOT
set -euo pipefail
top=$(cd "$(dirname "$0")/.." && pwd); cd "$top/out/mobian"; r=$(realpath "${ROOT:-$top/out/gtk/build/root}"); export ROOT=$r
if [ "${2:-}" != --inside ]; then exec unshare --map-auto --map-root-user --mount --pid --fork --kill-child "$top/mainline/build-gtk.sh" "$1" --inside; fi
export PATH=/usr/sbin:/usr/bin:/sbin:/bin; mount -t proc proc "$r/proc"; mount --rbind /dev "$r/dev"
cat /etc/resolv.conf > "$r/etc/resolv.conf" 2>/dev/null || true
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS="nocheck nodoc parallel=12" DEB_BUILD_PROFILES="nocheck noinsttest nodoc"
case $1 in
deps) chroot "$r" sh -c 'apt-get update -q && apt-get -y -q --no-install-recommends build-dep -Pnocheck,noinsttest,nodoc gtk4 && mkdir -p /src/gtk && cd /src/gtk && apt-get source -q --download-only gtk4 && ls' ;;
deb) mkdir -p debs "$r/src/gtk"; rm -f "$r"/src/gtk/*.patch; cp "$top"/mainline/mobian/patches/gtk4-*.patch "$r/src/gtk/"
  chroot "$r" bash -ec 'cd /src/gtk; rm -rf gtk4 deb *.deb; dpkg-source -x gtk4_*.dsc gtk4 >/dev/null; cd gtk4
    v=$(dpkg-parsechangelog -S Version); for p in ../*.patch; do patch -p1 < "$p"; done
    dh_testdir; debian/rules override_dh_auto_configure; cd debian/build/deb; ninja -j12 $(ninja -t targets all | grep -o "^gtk/libgtk-4\.so\.1\.[0-9.]*[0-9]:" | tr -d : | head -1)
    cd /src/gtk; apt-get download libgtk-4-1="$v" >/dev/null; dpkg-deb -R libgtk-4-1_*.deb deb; rm libgtk-4-1_*.deb
    new=$(ls gtk4/debian/build/deb/gtk/libgtk-4.so.1.*[0-9]); old=$(find deb -name "libgtk-4.so.1.*"); [ "$(basename "$new")" = "$(basename "$old")" ]
    # the same functions as in the original
    diff <(objdump -T "$old" | awk "\$3!~/UND/ && \$4!~/UND/{print \$NF}" | sort -u) <(objdump -T "$new" | awk "\$3!~/UND/ && \$4!~/UND/{print \$NF}" | sort -u)
    strip --strip-unneeded -o "$old" "$new"; sed -i "s/^Version: .*/Version: $v+moon1/" deb/DEBIAN/control
    (cd deb; find . -type f ! -path "./DEBIAN/*" -printf "%P\0" | sort -z | xargs -0 md5sum > DEBIAN/md5sums)
    dpkg-deb --root-owner-group -b deb /src/gtk/'; cp "$r"/src/gtk/libgtk-4-1_*.deb debs/; ls -la debs ;;
esac

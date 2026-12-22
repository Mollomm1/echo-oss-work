#!/bin/bash
# Run make for the phone's kernel in the build container.
# usage: scripts/kmake.sh <out-subdir> <make args...>     e.g. scripts/kmake.sh kernel echo_moon_defconfig
set -e
R=$(cd "$(dirname "$0")/.." && pwd); O=$1; shift
TREE=${TREE:-nougat-mt6737m}
mkdir -p "$R/out/$O"
exec docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e ARCH=arm64 \
  -e CROSS_COMPILE=/tc/bin/aarch64-linux-android- \
  -e KBUILD_BUILD_USER=echo-oss -e KBUILD_BUILD_HOST=docker \
  -v "$R/kernel-src:/src" -v "$R/out:/out" \
  -v "$R/tools/twrp-7.1/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9:/tc:ro" \
  -w "/src/$TREE" echo-twrp make O="/out/$O" -j"${JOBS:-12}" "$@"

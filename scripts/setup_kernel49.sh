#!/bin/bash
# Fetch the Linux 4.9 source (Meizu M5c, MT6737M) and apply the ECHO Moon port.
# usage: scripts/setup_kernel49.sh [target directory]     default: kernel-src/m5c-4.9
# build: export TREE=m5c-4.9
#        scripts/kmake.sh k49 V4701_FR1_defconfig && scripts/kmake.sh k49 Image.gz-dtb
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=${1:-$R/kernel-src/m5c-4.9}
URL=${URL:-https://github.com/ReMeizu/android_kernel_meizu_m5c}
BASE=18a5cf8ef79ff9e011cfab838d6400bdd61d3486
[ -e "$D" ] && { echo "$D already exists"; exit 1; }
git init -q "$D"
cd "$D"
git remote add origin "$URL"
git fetch -q --depth 1 origin $BASE
git -c core.symlinks=true checkout -q -B echo-moon $BASE
for p in "$R"/patches/kernel49-*; do
  echo "applying $(basename "$p")"
  case $p in *.xz) xz -dc "$p";; *) cat "$p";; esac | git apply --index --whitespace=nowarn
done
echo "tree $(git write-tree)"

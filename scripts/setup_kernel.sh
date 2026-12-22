#!/bin/bash
# Fetch the kernel source (Homtom HT17 Pro, MT6737M, 3.18.41) and apply the ECHO Moon port.
# usage: scripts/setup_kernel.sh [target directory]     default: kernel-src/nougat-mt6737m
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=${1:-$R/kernel-src/nougat-mt6737m}
URL=${URL:-https://github.com/vitekrus777/kernel-3.18-nougat-mt6737m}
BASE=ca8e98df073a509c1508c31412da922da58cd772
[ -e "$D" ] && { echo "$D already exists"; exit 1; }
git clone -q --no-checkout "$URL" "$D"
cd "$D"
git -c core.symlinks=true checkout -q -B echo-moon $BASE
for p in "$R"/patches/kernel-*.patch; do echo "applying $(basename "$p")"; git apply --index --whitespace=nowarn "$p"; done
echo "tree $(git write-tree)"

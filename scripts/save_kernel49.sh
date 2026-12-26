#!/bin/bash
# Save the Linux 4.9 port from kernel-src/m5c-4.9 as patches/kernel49-*.
# Patch 1 holds the driver folders taken over from the 3.18 source (GPU, Wi-Fi,
# secure chip), patch 2 everything else.
# usage: scripts/save_kernel49.sh
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=$R/kernel-src/m5c-4.9
M=drivers/misc/mediatek
OLD=("$M/gpu/gpu_mali/mali_midgard/mali-r12p1" "$M/connectivity/wlan/gen2" "$M/teei/V1.0")
# keep the configuration of the last build as the defconfig
if [ -f "$R/out/k49/.config" ]; then
  TREE=m5c-4.9 "$R/scripts/kmake.sh" k49 savedefconfig >/dev/null 2>&1
  cp "$R/out/k49/defconfig" "$D/arch/arm64/configs/V4701_FR1_defconfig"
fi
cd "$D"
GIT_INDEX_FILE=$(mktemp -u); export GIT_INDEX_FILE; trap 'rm -f "$GIT_INDEX_FILE"' EXIT
git read-tree HEAD
git add -A .
git add -f $M/base/power/spm_v1/pcm/*.bin arch/arm64/configs/V4701_FR1_defconfig
git diff --cached --binary HEAD -- "${OLD[@]}" | xz -9 -T0 > "$R/patches/kernel49-1-drivers-from-3.18.patch.xz"
git diff --cached --binary HEAD -- . "${OLD[@]/#/:(exclude)}" > "$R/patches/kernel49-2-echo-moon.patch"
echo "tree $(git write-tree)"
ls -l "$R"/patches/kernel49-*

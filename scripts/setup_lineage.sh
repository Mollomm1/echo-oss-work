#!/bin/bash
# Fetch LineageOS 14.1 without the parts this phone does not need (see lineage/local_manifest.xml).
# Stops when the disk gets too full.
# usage: scripts/setup_lineage.sh      result: tools/lineage-14.1
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=$R/tools/lineage-14.1; MIN_GB=${MIN_GB:-12}
mkdir -p "$D/.repo/local_manifests"; cd "$D"
cp "$R/lineage/local_manifest.xml" .repo/local_manifests/echo.xml
[ -e .repo/manifest.xml ] || repo init -q -u https://github.com/LineageOS/android.git -b cm-14.1 --depth=1 \
  -g default,-darwin,-mips,-x86 --no-clone-bundle </dev/null
repo sync -c -j"${JOBS:-8}" --no-tags --no-clone-bundle --force-sync --fail-fast </dev/null & P=$!
while kill -0 $P 2>/dev/null; do
  if [ "$(df -BG --output=avail "$D" | tail -1 | tr -dc 0-9)" -lt "$MIN_GB" ]; then
    echo "less than $MIN_GB GB free, stopping"; kill $P; exit 1
  fi
  sleep 5
done
wait $P
# The WebView package is kept in Git LFS, which repo does not fetch
git -C external/chromium-webview/prebuilt/arm64 lfs pull github

#!/bin/bash
# Fetch LineageOS 18.1 without the parts this phone does not need (see lineage-18.1/local_manifest.xml).
# and apply lineage-18.1/patches. Stops when the disk gets too full.
# usage: scripts/setup_lineage18.sh      result: tools/lineage-18.1
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=$R/tools/lineage-18.1; MIN_GB=${MIN_GB:-60}
mkdir -p "$D/.repo/local_manifests"; cd "$D"
cp "$R/lineage-18.1/local_manifest.xml" .repo/local_manifests/echo.xml
[ -e .repo/manifest.xml ] || repo init -q -u https://github.com/LineageOS/android.git -b lineage-18.1 --depth=1 \
  -g default,-darwin,-mips --no-clone-bundle </dev/null
repo sync -c -j"${JOBS:-8}" --no-tags --no-clone-bundle --force-sync </dev/null & P=$!
while kill -0 $P 2>/dev/null; do
  if [ "$(df -BG --output=avail "$D" | tail -1 | tr -dc 0-9)" -lt "$MIN_GB" ]; then
    echo "less than $MIN_GB GB free, stopping"; kill $P; exit 1
  fi
  sleep 5
done
wait $P
# The WebView package is kept in Git LFS, which repo does not fetch
git -C external/chromium-webview/prebuilt/arm64 lfs pull github
# protologtool needs a small library that is part of the test suite CTS, which is not fetched
if [ ! -e external/jsonlib ]; then
  mkdir -p external/jsonlib
  curl -sSfL "https://android.googlesource.com/platform/cts/+archive/refs/tags/android-11.0.0_r46/libs/json.tar.gz" |
    tar xz -C external/jsonlib
fi
# test/vts is only here for the build rules other tests refer to
touch test/vts/.find-ignore; rm -rf test/vts/tools/build/tasks
for p in "$R"/lineage-18.1/patches/*.patch; do
  t=$(basename "$p" .patch); t=${t//_//}
  git -C "$t" checkout -q -f . && git -C "$t" clean -qfd
  echo "patching $t"; git -C "$t" apply --whitespace=nowarn "$p"
done

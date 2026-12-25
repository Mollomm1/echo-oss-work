#!/usr/bin/env bash
# Build TWRP for the ECHO Moon in a container.
# Needs the twrp-7.1 minimal manifest synced in tools/twrp-7.1.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/tools/twrp-7.1
docker build -q -t echo-twrp "$ROOT/docker/twrp" > /dev/null
mkdir -p "$SRC/device/echo/V4701_FR1" "$ROOT/out"
P=$ROOT/patches/twrp-1-file-encryption.patch; REC=$SRC/bootable/recovery
git -C "$REC" apply --reverse --check "$P" 2>/dev/null || git -C "$REC" apply "$P"
docker run --rm -u "$(id -u):$(id -g)" --cpus "${CPUS:-10}" --memory "${MEM:-7g}" \
    -v "$SRC:/src" -v "$ROOT/device/echo/V4701_FR1:/src/device/echo/V4701_FR1:ro" \
    echo-twrp bash -c '
        set -e; export ALLOW_MISSING_DEPENDENCIES=true WITHOUT_CHECK_API=true
        set +e; source build/envsetup.sh > /dev/null; lunch omni_V4701_FR1-eng || exit 1; set -e
        make -j'"${JOBS:-10}"' recoveryimage'
cp "$SRC/out/target/product/V4701_FR1/recovery.img" "$ROOT/out/twrp-V4701_FR1.img"
ls -l "$ROOT/out/twrp-V4701_FR1.img"

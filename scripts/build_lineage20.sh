#!/bin/bash
# Build LineageOS 20 for the ECHO Moon in a container.
# Needs: tools/lineage-20 (scripts/setup_lineage20.sh), the unpacked stock system in out/stock-system and
# the 4.9 kernel in out/k49 (scripts/setup_kernel49.sh), out/stock-binder (scripts/build_stock_binder.sh) and
# out/stock-camera (scripts/build_camera_sensors.sh).
# usage: scripts/build_lineage20.sh [make goals]      default: systemimage bootimage
#        MEM=n    memory in MB the build may use (default 8500), the rest goes to swap
#        JOBS=n   parallel jobs (default 10)
#        VARIANT=user|userdebug|eng (default userdebug)
#        ECHO_TEST_BUILD=true   silent, and back to the bootloader when Android does not start
#        ANDROID_PGO_INSTRUMENT=hwui   libhwui that records a usage profile (LINEAGE20.md, "Speed")
# "installclean" as a goal does only that; run it on its own before the build that makes a release zip ("bacon"),
# otherwise system and vendor can get different build stamps and Android shows a warning at every start
set -e
R=$(cd "$(dirname "$0")/.." && pwd); S=$R/tools/lineage-20; V=$R/out/lineage20-vendor; O=$R/out/lineage20
MIN_GB=${MIN_GB:-15}; VARIANT=${VARIANT:-userdebug}; MEM=${MEM:-8500}; JOBS=${JOBS:-10}
mkdir -p "$V" "$S/device/echo/V4701_FR1" "$S/vendor/echo/V4701_FR1" "$O" "$R/out/logs"
[ -n "$SKIP_EXTRACT" ] || "$R/scripts/extract_blobs18.py" "$R/out/stock-system" "$R/out/k49/arch/arm64/boot/Image.gz-dtb" "$V" 20
echo "builder:x:$(id -u):$(id -g)::/tmp/home:/bin/bash" > "$R/out/lineage-passwd"
echo "$JOBS jobs, up to $MEM MB of memory"
docker run --rm --name lineage20-build --memory "${MEM}m" --memory-swap "$((MEM + 28672))m" --cpu-shares 256 \
  --cpus "${CPUS:-$(($(nproc) * 4 / 5))}" -u "$(id -u):$(id -g)" \
  -v "$S:/src" -v "$O:/out" -e OUT_DIR=/out -e HOME=/tmp/home -e USER=builder \
  -v "$R/lineage-20/device:/src/device/echo/V4701_FR1:ro" -v "$V:/src/vendor/echo/V4701_FR1:ro" \
  -v "$R/out/lineage-passwd:/etc/passwd:ro" \
  -e ALLOW_MISSING_DEPENDENCIES=true -e LC_ALL=C -e ECHO_TEST_BUILD="$ECHO_TEST_BUILD" -e ANDROID_PGO_INSTRUMENT="$ANDROID_PGO_INSTRUMENT" \
  -e _JAVA_OPTIONS="-Xmx3g" -e NINJA_HIGHMEM_NUM_JOBS=1 \
  echo-twrp bash -c '
    set -e
    mkdir -p $HOME
    . build/envsetup.sh >/dev/null
    lunch lineage_V4701_FR1-'"$VARIANT"'
    m -j'"$JOBS"' '"${*:-systemimage bootimage}"'' & P=$!
while kill -0 $P 2>/dev/null; do
  if [ "$(df -BG --output=avail "$R/out" | tail -1 | tr -dc 0-9)" -lt "$MIN_GB" ]; then
    echo "less than $MIN_GB GB free, stopping"; docker kill lineage20-build; exit 1
  fi
  sleep 5
done
wait $P

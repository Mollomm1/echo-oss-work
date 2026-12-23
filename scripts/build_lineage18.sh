#!/bin/bash
# Build LineageOS 18.1 for the ECHO Moon in a container.
# Needs: tools/lineage-18.1 (scripts/setup_lineage18.sh), the unpacked stock system in out/stock-system and
# the Android 11 kernel in out/kernel11 (scripts/kmake.sh kernel11 ...), out/stock-binder (scripts/build_stock_binder.sh).
# usage: scripts/build_lineage18.sh [make goals]      default: systemimage bootimage
#        MEM=n    memory in MB the build may use (default 8500), the rest goes to swap
#        JOBS=n   parallel jobs (default 10)
#        VARIANT=user|userdebug|eng (default userdebug)
#        ECHO_TEST_BUILD=true   silent, and back to the bootloader when Android does not start
set -e
R=$(cd "$(dirname "$0")/.." && pwd); S=$R/tools/lineage-18.1; V=$R/out/lineage18-vendor; O=$R/out/lineage18
MIN_GB=${MIN_GB:-15}; VARIANT=${VARIANT:-userdebug}; MEM=${MEM:-8500}; JOBS=${JOBS:-10}
mkdir -p "$V" "$S/device/echo/V4701_FR1" "$S/vendor/echo/V4701_FR1" "$O" "$R/out/logs"
[ -n "$SKIP_EXTRACT" ] || "$R/scripts/extract_blobs18.py" "$R/out/stock-system" "$R/out/kernel11/arch/arm64/boot/Image.gz-dtb" "$V"
echo "builder:x:$(id -u):$(id -g)::/tmp/home:/bin/bash" > "$R/out/lineage-passwd"
echo "$JOBS jobs, up to $MEM MB of memory"
docker run --rm --name lineage18-build --memory "${MEM}m" --memory-swap "$((MEM + 16384))m" --cpu-shares 256 \
  --cpus "${CPUS:-$(($(nproc) * 4 / 5))}" -u "$(id -u):$(id -g)" \
  -v "$S:/src" -v "$O:/out" -e OUT_DIR=/out -e HOME=/tmp/home -e USER=builder \
  -v "$R/lineage-18.1/device:/src/device/echo/V4701_FR1:ro" -v "$V:/src/vendor/echo/V4701_FR1:ro" \
  -v "$R/out/lineage-passwd:/etc/passwd:ro" \
  -e ALLOW_MISSING_DEPENDENCIES=true -e LC_ALL=C -e ECHO_TEST_BUILD="$ECHO_TEST_BUILD" \
  -e _JAVA_OPTIONS="-Xmx3g" -e NINJA_HIGHMEM_NUM_JOBS=1 \
  echo-twrp bash -c '
    set -e
    mkdir -p $HOME
    . build/envsetup.sh >/dev/null
    lunch lineage_V4701_FR1-'"$VARIANT"'
    m -j'"$JOBS"' '"${*:-systemimage bootimage}"'' & P=$!
while kill -0 $P 2>/dev/null; do
  if [ "$(df -BG --output=avail "$R/out" | tail -1 | tr -dc 0-9)" -lt "$MIN_GB" ]; then
    echo "less than $MIN_GB GB free, stopping"; docker kill lineage18-build; exit 1
  fi
  sleep 5
done
wait $P

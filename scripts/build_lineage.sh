#!/bin/bash
# Build LineageOS 14.1 for the ECHO Moon in the same container as TWRP.
# Needs: tools/lineage-14.1 (scripts/setup_lineage.sh), the unpacked stock system in out/stock-system and
# our kernel (scripts/kmake.sh).
# usage: scripts/build_lineage.sh [make goals]      default: bacon (the installable zip)
#        JOBS=n   parallel jobs (default: as many as the memory allows)
#        VARIANT=user|userdebug|eng (default userdebug)
set -e
R=$(cd "$(dirname "$0")/.." && pwd); S=$R/tools/lineage-14.1; V=$R/out/lineage-vendor
MIN_GB=${MIN_GB:-8}; VARIANT=${VARIANT:-userdebug}
# The container gets the free memory except 1.5 GB and stops itself before other programs suffer.
MEM=${MEM:-$(awk '/MemAvailable/{print int($2/1024)-1536}' /proc/meminfo)}; N=$(nproc)
JOBS=${JOBS:-$(( MEM / 700 < 2 ? 2 : MEM / 700 < N ? MEM / 700 : N ))}
mkdir -p "$V" "$S/device/echo/V4701_FR1" "$S/vendor/echo/V4701_FR1" "$R/out/lineage" "$R/out/logs"
"$R/scripts/extract_blobs.py" "$R/out/stock-system" "$R/out/kernel/arch/arm64/boot/Image.gz-dtb" "$V"
# The Jack server looks up the name of the user it runs as
echo "builder:x:$(id -u):$(id -g)::/tmp/home:/bin/bash" > "$R/out/lineage-passwd"
JACK="-Xmx3g -Dfile.encoding=UTF-8 -XX:+TieredCompilation -Djava.security.properties=/jack.security"
echo "$JOBS jobs, up to $MEM MB of memory"
docker run --rm --name lineage-build --memory "${MEM}m" --memory-swap "$((MEM + 4096))m" --cpu-shares 256 --cpus "${CPUS:-$(($(nproc) * 3 / 4))}" -u "$(id -u):$(id -g)" \
  -v "$S:/src" -v "$R/out/lineage:/out" -e OUT_DIR=/out \
  -v "$R/lineage/device:/src/device/echo/V4701_FR1:ro" -v "$V:/src/vendor/echo/V4701_FR1:ro" \
  -v "$R/docker/lineage/jack.security:/jack.security:ro" -v "$R/out/lineage-passwd:/etc/passwd:ro" \
  -e ANDROID_JACK_VM_ARGS="$JACK" -e HOME=/tmp/home \
  echo-twrp bash -c '
    set -e
    . build/envsetup.sh >/dev/null
    lunch lineage_V4701_FR1-'"$VARIANT"'
    make -j'"$JOBS"' '"${*:-bacon}"'' & P=$!
while kill -0 $P 2>/dev/null; do
  if [ "$(df -BG --output=avail "$R/out" | tail -1 | tr -dc 0-9)" -lt "$MIN_GB" ]; then
    echo "less than $MIN_GB GB free, stopping"; docker kill lineage-build; exit 1
  fi
  sleep 5
done
wait $P

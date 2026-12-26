#!/bin/bash
# Build the descriptions of the cameras (lineage-20/camera) for MediaTek's driver, which is 32-bit, and let the two
# libraries of the driver that look for them load them (in place of a library that ours loads in turn).
# Needs the compiler of LineageOS 20 and the unpacked stock system.
# usage: scripts/build_camera_sensors.sh      result: out/stock-camera/*.so, for vendor/lib
set -e
R=$(cd "$(dirname "$0")/.." && pwd); O=$R/out/stock-camera; L=$R/out/stock-system/vendor/lib
C=$(ls -d "$R"/tools/lineage-20/prebuilts/clang/host/linux-x86/clang-r*/bin | head -1)
mkdir -p "$O"; rm -f "${O:?}"/*.so
"$C/clang++" --target=armv7a-linux-androideabi24 -mcpu=cortex-a53 -mthumb -std=c++17 -O2 -fPIC -fvisibility=hidden \
  -fno-exceptions -fno-rtti -nostdlibinc -ffreestanding -Wall -Werror -shared -nostdlib -fuse-ld=lld \
  -Wl,-soname,libcam.sensors.so -Wl,--hash-style=both -Wl,-z,max-page-size=4096 -Wl,--no-undefined \
  -Wl,--allow-shlib-undefined -Wl,-s -o "$O/libcam.sensors.so" "$R/lineage-20/camera/sensors.cpp" \
  "$L"/libcam.{metadata,metadataprovider,halsensor,hal3a.v3.dng}.so "$R/out/stock-system/lib/libc.so"
python3 -I - "$L" "$O" <<'P'
import sys
stock, out = sys.argv[1:]
new = b'libcam.sensors.so'
for name, old in (('libcam.metadataprovider.so', b'libcam.hal3a.v3.dng.so'), ('libcam.halsensor.so', b'libcam.metadata.so')):
    data = open(f'{stock}/{name}', 'rb').read()
    if data.count(b'\0' + old + b'\0') != 1:
        sys.exit(f'{name}: {old.decode()} is not there once')
    open(f'{out}/{name}', 'wb').write(data.replace(b'\0' + old + b'\0', b'\0' + new.ljust(len(old), b'\0') + b'\0'))
P
for f in "$O"/*.so; do echo "$(basename "$f"): $(readelf -dW "$f" | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' ')"; done

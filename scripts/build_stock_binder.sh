#!/bin/bash
# Build Android 7's libbinder with the message format of Android 11, for the stock drivers in LineageOS 18.1.
# Needs the sources of both LineageOS versions and the unpacked stock system, which it is linked against.
# usage: scripts/build_stock_binder.sh      result: out/stock-binder/{lib,lib64}/libbinder.so
set -e
R=$(cd "$(dirname "$0")/.." && pwd); N=$R/tools/lineage-14.1; L=$R/tools/lineage-18.1; O=$R/out/stock-binder
C=$L/prebuilts/clang/host/linux-x86/clang-r383902b1
rm -rf "$O"; mkdir -p "$O/src/libs" "$O/lib" "$O/lib64"
cp -r "$N/frameworks/native/libs/binder" "$O/src/libs/"
patch -s -d "$O/src" -p1 < "$R/patches/stock-binder-android-11.patch"
SRC="$(sed -n '/^sources := /,/^$/p' "$O/src/libs/binder/Android.mk" | grep -o '[A-Za-z]*\.cpp') StockCompat.cpp"
for b in lib lib64; do
  if [ $b = lib64 ]; then T=aarch64-linux-android24; A=arm64; F="-mcpu=cortex-a53"
  else T=armv7a-linux-androideabi24; A=arm; F="-mcpu=cortex-a53 -mfpu=neon -mfloat-abi=softfp -mthumb"; fi
  I="-I$N/frameworks/native/include -I$N/system/core/include -I$N/libnativehelper/include"
  I="$I -isystem $N/external/libcxx/include -isystem $N/external/libcxxabi/include"
  I="$I -isystem $N/bionic/libc/arch-$A/include -isystem $N/bionic/libc/include -isystem $N/bionic/libc/kernel/uapi"
  I="$I -isystem $N/bionic/libc/kernel/common -isystem $N/bionic/libc/kernel/uapi/asm-$A"
  I="$I -isystem $N/bionic/libm/include"
  mkdir -p "$O/obj/$b"
  for s in $SRC; do
    echo "$N/prebuilts/clang/host/linux-x86/clang-2690385/bin/clang++ -target ${T%24} $F -nostdlibinc -nostdinc++ $I -std=gnu++14 -O2 -fPIC -funwind-tables -fno-exceptions -fno-rtti \
      -DANDROID -DNDEBUG -D_USING_LIBCXX -D__ANDROID_API__=24 -fstack-protector-strong -Wno-everything -U_FORTIFY_SOURCE \
      -c $s -o $O/obj/$b/${s%.cpp}.o"
  done | (cd "$O/src/libs/binder" && xargs -P "${JOBS:-6}" -d '\n' -n 1 sh -c)  # short names, so that no path ends up inside
  RT=$(find "$C" -name "libclang_rt.builtins-$( [ $b = lib64 ] && echo aarch64 || echo arm)-android.a" | head -1)
  "$C/bin/clang++" --target=$T $F -shared -nostdlib -fuse-ld=lld -Wl,-soname,libbinder.so -Wl,--no-undefined \
    -Wl,--hash-style=both -Wl,-z,max-page-size=4096 -o "$O/$b/libbinder.so" "$O/obj/$b"/*.o \
    -L"$R/out/stock-system/$b" -llog -lcutils -lutils -lc++ -ldl -lc -lm "$RT"
  "$C/bin/llvm-strip" --strip-unneeded "$O/$b/libbinder.so"
  # everything the stock libraries use must be there
  nm -D --defined-only "$O/$b/libbinder.so" | awk '{print $3}' | sort -u > "$O/$b.exports"
  nm -D --defined-only "$R/out/stock-system/$b/libbinder.so" | awk '{print $3}' | sort -u > "$O/$b.stock"
  comm -23 "$O/$b.stock" "$O/$b.exports" > "$O/$b.gone"
  echo "$b/libbinder.so: $(wc -l < "$O/$b.exports") symbols, $(wc -l < "$O/$b.gone") of the stock library missing"
done

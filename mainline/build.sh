#!/bin/bash
# Build the mainline kernel for the ECHO Moon.
# usage: mainline/build.sh [make targets]     result: out/mainline/Image.gz-dtb
#        VARIANT=qemu mainline/build.sh Image   kernel for a virtual machine
set -e
R=$(cd "$(dirname "$0")/.." && pwd); S=$R/kernel-src/mainline; O=$R/out/mainline${VARIANT:+-$VARIANT}
CONFIGS="$R/mainline/echo-moon.config${VARIANT:+ $R/mainline/$VARIANT.config}"
mkdir -p "$O"
mk() { make -C "$S" O="$O" ARCH=arm64 LLVM=1 KBUILD_BUILD_USER=echo-oss KBUILD_BUILD_HOST=local -j"${JOBS:-12}" "$@"; }
sum=$(cat $CONFIGS "$S/arch/arm64/configs/defconfig" | sha256sum)
if [ "$(cat "$O/.config-sum" 2>/dev/null)" != "$sum" ]; then
  # defconfig without the other platforms, then our options
  { grep -vE '^CONFIG_ARCH_|^CONFIG_.*=m$' "$S/arch/arm64/configs/defconfig"
    grep -oE '^CONFIG_ARCH_[A-Z0-9_]+' "$S/arch/arm64/configs/defconfig" | sed 's/.*/# & is not set/'
    echo CONFIG_ARCH_MEDIATEK=y
    cat $CONFIGS; } > "$O/.config"
  mk -s olddefconfig 2>&1 | grep -v "override: reassigning" || true
  echo "$sum" > "$O/.config-sum"
  [ -n "$VARIANT" ] || python3 -I "$R/mainline/check_config.py" "$R/mainline/echo-moon.config" "$O/.config"
fi
[ $# -gt 0 ] && { mk "$@"; exit; }
mk -s mediatek/mt6737m-echo-moon.dtb
mk -s Image.gz modules
rm -rf "$O/modroot"; mk -s modules_install INSTALL_MOD_PATH="$O/modroot" INSTALL_MOD_STRIP=1
cat "$O/arch/arm64/boot/Image.gz" "$O/arch/arm64/boot/dts/mediatek/mt6737m-echo-moon.dtb" > "$O/Image.gz-dtb"
ls -l "$O/arch/arm64/boot/Image" "$O/Image.gz-dtb"

#!/bin/bash
# Fetch Linux 7.3.11 and the driver of the Wi-Fi/Bluetooth chip, and apply the ECHO Moon port.
# usage: mainline/setup.sh [target directory]     default: kernel-src/mainline
#
#   patches/mainline-1-mt6735.mbox     support for the MT6735 family by the mt6735-mainline project
#                                      (https://gitlab.com/mt6735-mainline/linux) and Sonya Sireneva
#                                      (https://gitlab.com/sleirsgoevy/mt6735-linux), moved to 7.3.11
#   drivers/misc/mediatek              MT6625L driver from https://github.com/frank-w/BPI-Router-Linux
#   patches/mainline-2-echo-moon.patch our changes
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=$(realpath -m "${1:-$R/kernel-src/mainline}")
URL=${URL:-https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git}; TAG=v7.3.11
WIFI_URL=${WIFI_URL:-https://github.com/frank-w/BPI-Router-Linux}; WIFI=58250671e9d2a2c186463d980f486855460cdeb8
TREE=dca78a1b7989316ef083420b68f23754d112276c
[ -e "$D" ] && { echo "$D already exists"; exit 1; }
git init -q "$D"; cd "$D"; git config gc.auto 0
git fetch -q --depth 1 "$URL" tag $TAG
git checkout -q -b echo-7.3 $TAG
git -c user.name=echo-oss -c user.email=echo-oss@localhost am -q --whitespace=nowarn "$R/patches/mainline-1-mt6735.mbox"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
git init -q "$T"
git -C "$T" fetch -q --depth 1 --filter=blob:none "$WIFI_URL" $WIFI
git -C "$T" config remote.origin.url "$WIFI_URL"
git -C "$T" config remote.origin.promisor true
git -C "$T" checkout -q $WIFI -- drivers/misc/mediatek
cp -r "$T/drivers/misc/mediatek" drivers/misc/
git add -f drivers/misc/mediatek
git apply --index --whitespace=nowarn "$R/patches/mainline-2-echo-moon.patch"
[ "$(git write-tree)" = $TREE ] && echo "done, identical to the tested source" || { echo "the result differs from the tested source"; exit 1; }

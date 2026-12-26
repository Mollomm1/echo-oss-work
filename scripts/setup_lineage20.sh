#!/bin/bash
# Fetch LineageOS 20 without the parts this phone does not need (see lineage-20/local_manifest.xml)
# and apply lineage-20/patches. Stops when the disk gets too full.
# usage: scripts/setup_lineage20.sh      result: tools/lineage-20
set -e
R=$(cd "$(dirname "$0")/.." && pwd); D=$R/tools/lineage-20; MIN_GB=${MIN_GB:-90}
mkdir -p "$D/.repo/local_manifests"; cd "$D"
cp "$R/lineage-20/local_manifest.xml" .repo/local_manifests/echo.xml
[ -e .repo/manifest.xml ] || repo init -q -u https://github.com/LineageOS/android.git -b lineage-20.0 --depth=1 \
  -g default,-darwin,-mips --no-clone-bundle </dev/null
repo sync -c -j"${JOBS:-8}" --no-tags --no-clone-bundle --force-sync </dev/null & P=$!
while kill -0 $P 2>/dev/null; do
  if [ "$(df -BG --output=avail "$D" | tail -1 | tr -dc 0-9)" -lt "$MIN_GB" ]; then
    echo "less than $MIN_GB GB free, stopping"; kill $P; exit 1
  fi
  sleep 5
done
wait $P

# The compilers: these repositories hold many versions, take only those the build uses
partial() {	# path or path=repository, then patterns to check out
  local p=${1%=*} from=${1#*=}; shift
  if [ ! -e "$p/.git" ]; then
    git init -q "$p"
    git -C "$p" remote add origin "https://android.googlesource.com/platform/$from"
    git -C "$p" config remote.origin.promisor true
    git -C "$p" config remote.origin.partialclonefilter blob:none
    git -C "$p" fetch -q --depth 1 --filter=blob:none origin "$TAG"
  fi
  git -C "$p" sparse-checkout set --no-cone "$@"
  git -C "$p" checkout -q FETCH_HEAD
  # the build looks at all files; keep the Git data out of its way
  du -sh "$p" | cat
}
TAG=$(sed -n 's/.*<default revision="\(refs\/tags\/[^"]*\)".*/\1/p;s/.*name="aosp".*revision="\(refs\/tags\/[^"]*\)".*/\1/p' .repo/manifests/default.xml | head -1)
[ -n "$TAG" ] || TAG=$(tr '\n' ' ' < .repo/manifests/default.xml | grep -oE 'refs/tags/android-13[^"]*' | head -1)
CLANG=$(sed -n 's/.*ClangDefaultVersion *= *"\(.*\)"/\1/p' build/soong/cc/config/global.go)
RUST=$(sed -n 's/.*RustDefaultVersion *= *"\(.*\)"/\1/p' build/soong/rust/config/global.go)
echo "$TAG, $CLANG, rust $RUST"
# clang-3289846 is for RenderScript
partial prebuilts/clang/host/linux-x86 '/*' '!/clang-*/' '!/clang-*.bazel' "/$CLANG/" '/clang-stable/' '/clang-3289846/'
partial prebuilts/rust '/*' '!/darwin-x86/' '!/linux-x86/*' '!/linux-musl-x86/' "/linux-x86/$RUST/" '/linux-x86/stable/'

# Two small libraries the build tools need, from repositories which are otherwise left out
partial sdk '/annotations/'
# not at cts/, the build would then look for the rest of it
partial external/cts-json=cts '/libs/json/Android.bp' '/libs/json/src/'

# The WebView package is kept in Git LFS, which repo does not fetch
git -C external/chromium-webview/prebuilt/arm64 lfs pull github

for p in "$R"/lineage-20/patches/*.patch; do
  [ -e "$p" ] || continue
  t=$(basename "$p" .patch); t=${t//_//}
  git -C "$t" checkout -q -f . && git -C "$t" clean -qfd
  echo "patching $t"; git -C "$t" apply --whitespace=nowarn "$p"
done

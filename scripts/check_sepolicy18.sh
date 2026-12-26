#!/bin/bash
# Compile the SELinux policy of LineageOS 18.1 (or 20: LOS=20) for this phone in a few seconds, including Android's own neverallow
# rules, and check the label files. The real build does the same, but takes minutes.
# usage: scripts/check_sepolicy18.sh [userdebug|user]       result: out/sepolicy{18,20}/{sepolicy.conf,sepolicy}
R=$(cd "$(dirname "$0")/.." && pwd); LOS=${LOS:-18}
case $LOS in 20) S=$R/tools/lineage-20; DT=lineage-20;; *) S=$R/tools/lineage-18.1; DT=lineage-18.1;; esac
P=$S/system/sepolicy; L=$S/device/lineage/sepolicy/common
D=$R/$DT/device/sepolicy; H=$R/out/lineage$LOS/host/linux-x86/bin; O=$R/out/sepolicy$LOS; mkdir -p "$O"
HAL1=$L/../legacy-common/public/legacy-camera-hal1; [ "$LOS" = 20 ] && HAL1=
SYSTEM="$P/public $P/private $L/public $HAL1 $L/private"
compile() {  # name, directories
  local n=$1 files=() t d f; shift
  for t in security_classes initial_sids access_vectors global_macros neverallow_macros mls_macros mls_decl mls \
      policy_capabilities te_macros attributes ioctl_defines ioctl_macros '*.te' roles_decl roles users \
      initial_sid_contexts fs_use genfs_contexts port_contexts; do
    for d; do for f in $d/$t; do [ -f "$f" ] && files+=("$f"); done; done
  done
  m4 --fatal-warnings -D mls_num_sens=1 -D mls_num_cats=1024 -D target_build_variant="$V" \
    -D target_with_dexpreopt=true -D target_arch=arm64 -D target_with_asan=false -D target_with_native_coverage=false \
    -D target_full_treble=false -D target_compatible_property=false -D target_treble_sysprop_neverallow=true \
    -D target_enforce_sysprop_owner=true -D target_enforce_debugfs_restriction=false -D target_recovery=false \
    -D target_exclude_build_test=false -D target_requires_insecure_execmem_for_swiftshader=false \
    -s "${files[@]}" > "$O/$n.conf" || exit 1
  "$H/checkpolicy" $CIL -M -c 30 -o "$O/$n" "$O/$n.conf" > "$O/$n.log" 2>&1 && return
  grep -E "neverallow on|ERROR|error|conflict" "$O/$n.log" | sort -u | head -60
  echo "the policy has mistakes, see $O/$n.log"; exit 1
}
V=${1:-userdebug}
# the build checks these two parts alone first; the phone's part sees only what Android declares public
compile system_sepolicy $SYSTEM
VENDOR="$P/vendor $L/dynamic $L/vendor $D"
CIL=-C compile vendor_sepolicy.cil "$P/public" "$L/public" $HAL1 "$P/reqd_mask" $VENDOR
compile sepolicy $SYSTEM $VENDOR
for f in file property service; do
  o=; [ $f = property ] && o=-p; [ $f = service ] && o=-s
  cat "$P"/{private,vendor}/${f}_contexts "$L"/{private,dynamic,vendor}/${f}_contexts "$D/${f}_contexts" 2>/dev/null |
    grep -vE '^ *#' | m4 -s - 2>/dev/null | grep -v '^#line' > "$O/${f}_contexts"
  "$H/checkfc" $o "$O/sepolicy" "$O/${f}_contexts" 2>&1 | head -5
done
"$H/sepolicy_tests" $([ "${LOS:-18}" = 18 ] && echo -l "$H/../lib64/libsepolwrap.so") -f "$O/file_contexts" -p "$O/sepolicy" || exit 1
echo "policy: $(stat -c %s "$O/sepolicy") bytes, $(grep -c '^allow' "$O/sepolicy.conf") allow rules, permissive: $(grep -oP '^permissive \K\w+' "$O/sepolicy.conf" | tr '\n' ' ')"

#!/vendor/bin/sh
# Runs before Android loads or creates the keys of /data.
# On the first start after formatting or a factory reset, the recovery may have left a /data/media/0 behind: a new one
# without encryption, or the old one, encrypted with keys that are gone. Android can only use an empty folder there,
# and would not start.
M=/data/media/0
[ -e /data/unencrypted/key ] && exit 0  # not the first start
[ -e /data/system ] && exit 0           # data of a version without encryption: has to be formatted, leave it alone
[ -d $M ] || exit 0
flags=$(toybox_vendor lsattr -d $M)
case ${flags%% *} in
*E*) rm -rf $M ;;                       # nobody can read this any more
*) rm -rf $M/TWRP $M/*.zip; rmdir $M ;; # settings of TWRP and the installed zip
esac
[ -d $M ] && mv $M /data/media/before-encryption.$(date +%s)
exit 0

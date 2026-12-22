#!/sbin/sh
# Bring up the Microtrust TEE, which holds the /data encryption key.
# Runs from init before the recovery GUI. The TEE image, its daemon and the
# keystore HAL are copied from the installed stock system, which is only
# mounted read-only and is unmounted again: they are proprietary and too big
# for the recovery partition. Without them TWRP starts, but cannot decrypt.
SYS=/dev/block/platform/mtk-msdc.0/11230000.msdc0/by-name/system
MNT=/tee_system
LOG=/tmp/tee-start.log
exec > $LOG 2>&1

i=0
while [ ! -e $SYS ] && [ $i -lt 5 ]; do sleep 1; i=$((i+1)); done
mkdir -p $MNT
if ! mount -t ext4 -o ro,noload $SYS $MNT; then
    echo "cannot mount system"; rmdir $MNT; exit 0
fi
for f in bin/teei_daemon thh/soter.raw lib64/hw/keystore.mt6737m.so; do
    mkdir -p /vendor/${f%/*}
    cp $MNT/vendor/$f /vendor/$f || echo "missing $f"
done
umount $MNT && rmdir $MNT
[ -f /vendor/bin/teei_daemon ] && [ -f /vendor/thh/soter.raw ] || exit 0
chmod 0755 /vendor/bin/teei_daemon

# the daemon asks for the stock linker path; /system is still an empty
# directory of the ramdisk here
mkdir -p /system/bin
ln -s /sbin/linker64 /system/bin/linker64

# same permissions as the stock init.microtrust.rc
cd /dev
chown system:system teei_client teei_config tz_vfs emmcrpmb0
chown system teei_fp ut_keymaster
chmod 0666 teei_client teei_fp ut_keymaster
chmod 0660 teei_config tz_vfs emmcrpmb0

# The daemon's init thread boots the TEE inside one ioctl. When keymaster is
# usable, that ioctl parks on a semaphore ("down") until Android reports that
# /data is ready, which never happens here, so soter.teei.init stays at
# INIT_START. Being parked for 3 polls in a row is our ready signal.
start teei_daemon
i=0; parked=0
while [ $parked -lt 3 ] && [ $i -lt 100 ]; do
    usleep 100000; i=$((i+1))
    now=0
    for t in /proc/$(pidof teei_daemon)/task/*/wchan; do
        [ "$(cat $t 2>/dev/null)" = down ] && now=1
    done
    [ $now = 1 ] && parked=$((parked+1)) || parked=0
done
if [ $parked -ge 3 ]; then
    echo "TEE ready after ${i}00 ms, uptime $(cut -d' ' -f1 /proc/uptime)"
else
    # keymaster calls would block forever: hide the HAL so that TWRP starts
    echo "TEE not ready after ${i}00 ms, decryption disabled"
    rm -f /vendor/lib64/hw/keystore.mt6737m.so
fi
rm /system/bin/linker64; rmdir /system/bin
exit 0

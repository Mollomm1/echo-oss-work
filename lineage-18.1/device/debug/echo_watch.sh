# Test builds only: restart the phone when /data is not ready after 2 minutes or Android is not up after 12 minutes.
# What happened until then, or until Android restarted by itself, is kept in /cache/echo_watch.
save() {
    mkdir -p /cache/echo_watch
    dmesg > /cache/echo_watch/dmesg.txt
    getprop > /cache/echo_watch/getprop.txt
    ps -AT -o PID,TID,PPID,STAT,WCHAN,NAME > /cache/echo_watch/ps.txt
    timeout 2 logcat -d -b all > /cache/echo_watch/logcat.txt
    sync
}
trap 'save; exit 0' TERM
i=0
while [ $i -lt 720 ]; do
    [ "$(getprop sys.boot_completed)" = 1 ] && exit 0
    [ -e /data/local/tmp/stay ] && exit 0
    [ $i -ge 120 ] && [ "$(getprop ro.persistent_properties.ready)" != true ] && break
    sleep 1
    i=$((i + 1))
done
save
reboot bootloader &
# init may be stuck too
sleep 30
echo b > /proc/sysrq-trigger

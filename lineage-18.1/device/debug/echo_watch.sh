# Test builds only: return to the bootloader when Android is not up after 12 minutes
i=0
while [ $i -lt 72 ]; do
    [ "$(getprop sys.boot_completed)" = 1 ] && exit 0
    [ -e /data/local/tmp/stay ] && exit 0
    sleep 10
    i=$((i + 1))
done
reboot bootloader

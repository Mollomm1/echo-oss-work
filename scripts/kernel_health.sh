#!/bin/bash
# Read-only look at a phone running a test kernel in TWRP (root adb).
S() { echo "== $1"; shift; adb shell "$@" 2>&1 | cut -c1-190; }
S version "cat /proc/version; uptime"
S input "grep Name /proc/bus/input/devices"
S display "cat /sys/class/graphics/fb0/virtual_size; cat /sys/class/leds/lcd-backlight/brightness; dmesg | grep -iE 'lcm|v4701' | head -5"
S cpu "cat /sys/devices/system/cpu/online; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_frequencies; free -m"
S battery 'cd /sys/class/power_supply/battery; for f in status health capacity batt_vol batt_temp present TemperatureR InstatVolt BatteryAverageCurrent ChargerVoltage; do echo "$f $(cat $f 2>/dev/null)"; done; ls /sys/class/power_supply'
S thermal 'for z in /sys/class/thermal/thermal_zone*; do echo "$(cat $z/type) $(cat $z/temp)"; done'
S i2c 'for d in /sys/bus/i2c/devices/*-*; do [ -e $d/driver ] && echo "$(basename $d) $(basename $(readlink $d/driver))"; done'
S sensors 'cat /sys/bus/platform/drivers/als_ps/als /sys/bus/platform/drivers/als_ps/ps /sys/bus/platform/drivers/gsensor/sensordata /sys/bus/platform/drivers/gsensor/chipinfo'
S storage 'ls /dev/block/platform/*/by-name | wc -l; mount | grep mmcblk; ls -l /dev/yl_params1 /dev/tee* /dev/ut* /dev/teei* 2>/dev/null'
S problems "dmesg | grep -iE 'WARNING: CPU|BUG|oops|Unable to handle|hung|timeout|call trace' | head -20"

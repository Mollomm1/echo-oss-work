#!/bin/bash
# Read-only look at Android on a test kernel, through the normal adb shell.
S() { echo "== $1"; shift; timeout 20 adb shell "$@" 2>&1 | cut -c1-180; }
S kernel "cat /proc/version | cut -c1-60; uptime"
S battery "dumpsys battery | grep -E 'level|status|temperature|voltage|powered'"
S wifi "dumpsys wifi | grep -E '^Wi-Fi is|mNetworkInfo ' | sed -E 's/extra: [^,]*/extra: ***/' | head -3; ip link | grep -E 'wlan|p2p' | cut -c1-90"
S bluetooth "dumpsys bluetooth_manager | grep -E 'enabled:|state:' | head -3"
S modem "getprop gsm.version.baseband; getprop gsm.sim.state; getprop gsm.operator.alpha | sed 's/[^,]/x/g'; getprop init.svc.ril-daemon-mtk; getprop init.svc.gsm0710muxd; dumpsys telephony.registry | grep -oE 'mServiceState=[0-9]+ [0-9]+|mSignalStrength=SignalStrength: [-0-9 ]+' | head -4"
S sensors "dumpsys sensorservice | grep -E '^0x|h/w sensors'; dumpsys sensorservice | grep -A3 'last .* events' | head -12"
S audio "cat /proc/asound/cards; dumpsys media.audio_flinger | grep -cE 'Output thread'"
S camera "dumpsys media.camera | grep -E 'Number of camera|Facing|Orientation|Resource' | head -8"
S graphics "dumpsys SurfaceFlinger | grep -E 'GLES:|refresh-rate'"
S storage "df | grep -E '/system|/data|/cache|/storage'; ls /storage"
S crashes "getprop debug.mtk.aee.db; logcat -b crash -d | grep -E 'Process|signal|pid:' | head -12; getprop | grep 'init.svc' | grep -E 'restarting' "

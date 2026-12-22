// The battery driver reports the voltage in millivolts (batt_vol). healthd expects microvolts and divides by
// 1000, so Android showed "4". This reads the value again and passes it on unchanged. Everything else, such as
// the animation while charging, is LineageOS's own code.
#include <healthd/healthd.h>
#include <stdio.h>

#define healthd_board_battery_update healthd_board_battery_update_cm
#include "healthd_board_cm.cpp"
#undef healthd_board_battery_update

int healthd_board_battery_update(struct android::BatteryProperties* props) {
    FILE* f = fopen("/sys/class/power_supply/battery/batt_vol", "re");
    if (f != nullptr) {
        int millivolts;
        if (fscanf(f, "%d", &millivolts) == 1) props->batteryVoltage = millivolts;
        fclose(f);
    }
    return 1;  // no periodic battery line in the kernel log
}

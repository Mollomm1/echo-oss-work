/*
 * Tells Android how hot the phone is, so that it warns and switches itself off in an orderly way before the kernel
 * cuts the power (processor 117 degrees, board 95, battery 60). Slowing down the processor and the charging is the
 * work of the kernel. It takes the place of the stock program thermald, which reported to an app that only the stock
 * system has.
 */
#define LOG_TAG "thermal-echo"

#include <dirent.h>
#include <stdio.h>

#include <chrono>
#include <cmath>
#include <condition_variable>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include <android-base/file.h>
#include <android-base/logging.h>
#include <android-base/parseint.h>
#include <android-base/strings.h>
#include <android/hardware/thermal/2.0/IThermal.h>
#include <hidl/HidlTransportSupport.h>

using namespace std::chrono_literals;
using android::sp;
using android::base::ReadFileToString;
using android::hardware::hidl_vec;
using android::hardware::interfacesEqual;
using android::hardware::Return;
using android::hardware::Void;
using android::hardware::thermal::V1_0::CpuUsage;
using android::hardware::thermal::V1_0::ThermalStatus;
using android::hardware::thermal::V1_0::ThermalStatusCode;
using android::hardware::thermal::V2_0::CoolingType;
using android::hardware::thermal::V2_0::IThermal;
using android::hardware::thermal::V2_0::IThermalChangedCallback;
using android::hardware::thermal::V2_0::TemperatureThreshold;
using android::hardware::thermal::V2_0::TemperatureType;
using android::hardware::thermal::V2_0::ThrottlingSeverity;
using CoolingDevice1 = android::hardware::thermal::V1_0::CoolingDevice;
using CoolingDevice2 = android::hardware::thermal::V2_0::CoolingDevice;
using Temperature1 = android::hardware::thermal::V1_0::Temperature;
using Temperature2 = android::hardware::thermal::V2_0::Temperature;
using TemperatureType1 = android::hardware::thermal::V1_0::TemperatureType;

static const std::string kDir = "/sys/devices/virtual/thermal/";
static constexpr int kLevels = static_cast<int>(ThrottlingSeverity::SHUTDOWN) + 1;
static constexpr int kShutdown = kLevels - 1;
static constexpr float kCoolDown = 2;  // degrees below a limit before its level ends

struct Sensor {
    const char* zone;  // the kernel's name
    const char* name;
    TemperatureType type;
    // from this temperature on: none, light, moderate, severe, critical, emergency (Android warns), shutdown
    float limits[kLevels];
    float fast;        // look every second from here on
    std::string dir;
    int level;
    int over;          // readings in a row above the shutdown limit
};

static Sensor gSensors[] = {
        // The stock system also asks Android to switch off at 100 degrees
        {"mtktscpu", "cpu", TemperatureType::CPU, {NAN, NAN, NAN, 90, NAN, NAN, 100}, 80, "", 0, 0},
        // Next to the processor, so warmer than the case
        {"mtktsAP", "board", TemperatureType::SKIN, {NAN, 45, 49, 53, 55, 57, 75}, 53, "", 0, 0},
        // Android alone would wait until 68 degrees
        {"mtktsbattery", "battery", TemperatureType::BATTERY, {NAN, NAN, NAN, 50, 53, 55, 58}, 53, "", 0, 0},
};

static bool readLong(const std::string& file, long* value) {
    std::string s;
    return ReadFileToString(file, &s) && android::base::ParseInt(android::base::Trim(s), value);
}

static bool hasType(const std::string& dir, const std::string& name) {
    std::string type;
    return !dir.empty() && ReadFileToString(dir + "/type", &type) && android::base::Trim(type) == name;
}

/* Read a value of /sys/devices/virtual/thermal/<prefix>N whose type is name. *dir keeps the place of the last time, but
 * the kernel sets some sensors up anew when thermal_manager gives it the limits, after this service has started. */
static bool readByType(const std::string& prefix, const std::string& name, const std::string& file,
                       std::string* dir, long* value) {
    if (!hasType(*dir, name)) {
        dir->clear();
        DIR* d = opendir(kDir.c_str());
        if (!d) return false;
        while (dirent* e = readdir(d))
            if (android::base::StartsWith(e->d_name, prefix) && hasType(kDir + e->d_name, name))
                *dir = kDir + e->d_name;
        closedir(d);
    }
    return !dir->empty() && readLong(*dir + file, value);
}

static float readTemperature(Sensor* s) {
    long t;
    // -127 degrees stand for a sensor that does not answer
    if (!readByType("thermal_zone", s->zone, "/temp", &s->dir, &t) || t <= -40000 || t >= 150000) return NAN;
    return t / 1000.0f;
}

static ThermalStatus result(bool ok, const char* message = "no such sensor") {
    ThermalStatus s;
    s.code = ok ? ThermalStatusCode::SUCCESS : ThermalStatusCode::FAILURE;
    if (!ok) s.debugMessage = message;
    return s;
}

class Thermal : public IThermal {
  public:
    Thermal() { std::thread([this] { watch(); }).detach(); }

    Return<void> getTemperatures(getTemperatures_cb cb) override {
        std::vector<Temperature1> list;
        std::lock_guard<std::mutex> lock(mLock);
        for (Sensor& s : gSensors) {
            Temperature1 t;
            t.type = static_cast<TemperatureType1>(s.type);
            t.name = s.name;
            t.currentValue = readTemperature(&s);
            t.throttlingThreshold = s.limits[static_cast<int>(ThrottlingSeverity::SEVERE)];
            t.shutdownThreshold = s.limits[kShutdown];
            t.vrThrottlingThreshold = NAN;
            list.push_back(t);
        }
        cb(result(true), list);
        return Void();
    }

    Return<void> getCpuUsages(getCpuUsages_cb cb) override {
        std::vector<CpuUsage> list;
        std::string stat;
        ReadFileToString("/proc/stat", &stat);
        std::vector<std::string> lines = android::base::Split(stat, "\n");
        std::string online;
        for (int cpu = 0; ReadFileToString("/sys/devices/system/cpu/cpu" + std::to_string(cpu) + "/online", &online);
             cpu++) {
            CpuUsage u;
            u.name = "cpu" + std::to_string(cpu);
            u.active = u.total = 0;
            u.isOnline = android::base::Trim(online) == "1";
            for (const std::string& line : lines) {
                // user nice system idle iowait irq softirq steal; a core that is switched off has no line
                unsigned long long v[8] = {};
                if (!android::base::StartsWith(line, std::string(u.name) + " ")) continue;
                sscanf(line.c_str(), "%*s %llu %llu %llu %llu %llu %llu %llu %llu", v, v + 1, v + 2, v + 3, v + 4,
                       v + 5, v + 6, v + 7);
                for (unsigned long long n : v) u.total += n;
                u.active = u.total - v[3] - v[4];
            }
            list.push_back(u);
        }
        cb(result(!list.empty(), "cannot read the processor's state"), list);
        return Void();
    }

    Return<void> getCoolingDevices(getCoolingDevices_cb cb) override {
        cb(result(true), hidl_vec<CoolingDevice1>());  // no fan
        return Void();
    }

    Return<void> getCurrentTemperatures(bool filter, TemperatureType type, getCurrentTemperatures_cb cb) override {
        std::vector<Temperature2> list;
        std::lock_guard<std::mutex> lock(mLock);
        for (Sensor& s : gSensors)
            if (!filter || s.type == type) list.push_back(describe(s, readTemperature(&s)));
        cb(result(!list.empty()), list);
        return Void();
    }

    Return<void> getTemperatureThresholds(bool filter, TemperatureType type,
                                          getTemperatureThresholds_cb cb) override {
        std::vector<TemperatureThreshold> list;
        for (const Sensor& s : gSensors) {
            if (filter && s.type != type) continue;
            TemperatureThreshold t;
            t.type = s.type;
            t.name = s.name;
            for (int i = 0; i < kLevels; i++) {
                t.hotThrottlingThresholds[i] = s.limits[i];
                t.coldThrottlingThresholds[i] = NAN;
            }
            t.vrThrottlingThreshold = NAN;
            list.push_back(t);
        }
        cb(result(!list.empty()), list);
        return Void();
    }

    Return<void> getCurrentCoolingDevices(bool filter, CoolingType type, getCurrentCoolingDevices_cb cb) override {
        std::vector<CoolingDevice2> list;
        std::lock_guard<std::mutex> lock(mLock);
        long state;
        if ((!filter || type == CoolingType::CPU) &&
            readByType("cooling_device", "cpu_adaptive_0", "/cur_state", &mCooler, &state))
            list.push_back({CoolingType::CPU, "cpu", static_cast<uint64_t>(state)});
        cb(result(!list.empty(), "no such cooling device"), list);
        return Void();
    }

    Return<void> registerThermalChangedCallback(const sp<IThermalChangedCallback>& callback, bool filter,
                                                TemperatureType type,
                                                registerThermalChangedCallback_cb cb) override {
        std::lock_guard<std::mutex> lock(mLock);
        bool known = false;
        for (const Listener& l : mListeners) known |= interfacesEqual(l.callback, callback);
        bool ok = callback != nullptr && !known;
        if (ok) mListeners.push_back({callback, filter, type});
        mWake.notify_all();
        cb(result(ok, "no callback, or registered already"));
        return Void();
    }

    Return<void> unregisterThermalChangedCallback(const sp<IThermalChangedCallback>& callback,
                                                  unregisterThermalChangedCallback_cb cb) override {
        std::lock_guard<std::mutex> lock(mLock);
        cb(result(callback != nullptr && remove(callback), "not registered"));
        return Void();
    }

  private:
    struct Listener {
        sp<IThermalChangedCallback> callback;
        bool filter;
        TemperatureType type;
    };

    static Temperature2 describe(const Sensor& s, float value) {
        Temperature2 t;
        t.type = s.type;
        t.name = s.name;
        t.value = value;
        t.throttlingStatus = static_cast<ThrottlingSeverity>(s.level);
        return t;
    }

    bool remove(const sp<IThermalChangedCallback>& callback) {
        for (auto l = mListeners.begin(); l != mListeners.end(); ++l)
            if (interfacesEqual(l->callback, callback)) {
                mListeners.erase(l);
                return true;
            }
        return false;
    }

    /* The level for a temperature. It only falls once the phone is a little cooler than the limit. */
    static int levelFor(Sensor* s, float t) {
        int level = 0;
        for (int i = 1; i < kShutdown; i++)
            if (t >= s->limits[i] || (s->level >= i && t >= s->limits[i] - kCoolDown)) level = i;
        // one wrong reading must not switch the phone off
        s->over = t >= s->limits[kShutdown] ? s->over + 1 : 0;
        return s->over >= 3 ? kShutdown : level;
    }

    /* Looks at the sensors while Android listens. The clock of this wait stands still while the phone sleeps. */
    void watch() {
        std::unique_lock<std::mutex> lock(mLock);
        while (true) {
            mWake.wait(lock, [this] { return !mListeners.empty(); });
            bool fast = false;
            std::vector<Temperature2> changed;
            for (Sensor& s : gSensors) {
                float t = readTemperature(&s);
                if (std::isnan(t)) continue;
                fast |= t >= s.fast;
                int level = levelFor(&s, t);
                if (level == s.level) continue;
                LOG(WARNING) << s.name << " at " << t << " degrees, level " << s.level << " -> " << level;
                s.level = level;
                changed.push_back(describe(s, t));
            }
            std::vector<Listener> listeners = mListeners;
            lock.unlock();
            std::vector<sp<IThermalChangedCallback>> gone;
            for (const Temperature2& t : changed)
                for (const Listener& l : listeners)
                    if ((!l.filter || l.type == t.type) && !l.callback->notifyThrottling(t).isOk())
                        gone.push_back(l.callback);
            std::this_thread::sleep_for(fast ? 1s : 5s);
            lock.lock();
            for (const auto& callback : gone) remove(callback);
        }
    }

    std::string mCooler;
    std::mutex mLock;  // for the sensors and the listeners
    std::condition_variable mWake;
    std::vector<Listener> mListeners;
};

int main() {
    android::hardware::configureRpcThreadpool(1, true);
    sp<IThermal> service = new Thermal();
    if (service->registerAsService() != android::OK) {
        LOG(ERROR) << "cannot register";
        return 1;
    }
    android::hardware::joinRpcThreadpool();
    return 1;
}

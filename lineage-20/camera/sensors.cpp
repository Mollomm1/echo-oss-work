// Descriptions of the two cameras of the ECHO Moon for MediaTek's camera3 driver.
//
// The stock driver contains the newer interface (camera3) next to the old one, but ECHO's Android 7 never used it, so
// nobody described the sensors: the driver looks for functions named after the sensor, finds none, and tells Android
// nothing about the cameras. Android 12 and later only know the newer interface.
//
// MediaTek's own descriptions of two sensors with the same number of pixels are part of the driver: IMX219 for the
// rear camera (HI843S), OV2680 for the front camera (SP2509). They are the basis here, and only what differs is set.
// scripts/build_camera_sensors.sh builds this file.
#include "mtk_metadata.h"
using namespace NSCam;

#define STATIC(PART, NAME) constructCustStaticMetadata_DEVICE_##PART##_SENSOR_DRVNAME_##NAME##_MIPI_RAW
#define DEFAULTS(NAME) constructCustRequestMetadata_SENSOR_DRVNAME_##NAME##_MIPI_RAW
extern "C" {
#define PARTS(NAME)                                                                                             \
    int STATIC(CAMERA, NAME)(IMetadata&, void const*);    int STATIC(LENS, NAME)(IMetadata&, void const*);      \
    int STATIC(SENSOR, NAME)(IMetadata&, void const*);    int STATIC(TUNING_3A, NAME)(IMetadata&, void const*); \
    int STATIC(FLASHLIGHT, NAME)(IMetadata&, void const*); int STATIC(SCALER, NAME)(IMetadata&, void const*);   \
    int STATIC(FEATURE, NAME)(IMetadata&, void const*);   int STATIC(REQUEST, NAME)(IMetadata&, void const*);   \
    int DEFAULTS(NAME)(IMetadata&, int);
PARTS(IMX219) PARTS(OV2680)
#pragma GCC visibility push(default)
PARTS(HI843S) PARTS(SP2509)
int constructCustStaticMetadata_DEVICE_CAMERA_COMMON(IMetadata&, void const*);
#pragma GCC visibility pop
}

namespace {
struct Sensor {
    int width, height;
    int preview_width, preview_height;  // what the sensor sends for the screen; photos and video use all pixels
    float pixel_um;                     // size of one pixel
    uint8_t colors;                     // colour of the first pixels: 0 RGGB, 1 GRBG, 2 GBRG, 3 BGGR
    float aperture, focal;              // as in the photos of the stock system
    int orientation;
    bool rear;                          // autofocus and flash
};
constexpr Sensor kRear = {3264, 2448, 1632, 1224, 1.12f, 2, 2.4f, 3.5f, 90, true};
constexpr Sensor kFront = {1600, 1200, 1600, 1200, 1.75f, 3, 2.8f, 3.5f, 270, false};

enum { kJpeg = 33, kPrivate = 34, kYuv = 35 };  // Android's numbers of the picture formats
// Sizes of the photos, and of the pictures for screen, video and apps. The hardware works in blocks of 16 lines,
// hence MediaTek's 1088.
constexpr MSize kPhotos[] = {{3264, 2448}, {2560, 1920}, {1920, 1088}, {1600, 1200}, {1280, 960}, {1280, 720},
                             {640, 480}, {320, 240}};
constexpr MSize kStreams[] = {{1920, 1088}, {1920, 1080}, {1440, 1080}, {1280, 960}, {1280, 720}, {720, 480},
                              {640, 480}, {352, 288}, {320, 240}, {176, 144}};

template <typename T, typename... V>
void set(IMetadata& m, uint32_t tag, V const&... values) {
    IMetadata::IEntry e(tag);
    (e.push_back(T(values), Type2Type<T>()), ...);
    m.update(tag, e);
}
template <typename... V> void bytes(IMetadata& m, uint32_t tag, V... v) { set<uint8_t>(m, tag, v...); }
template <typename... V> void ints(IMetadata& m, uint32_t tag, V... v) { set<int32_t>(m, tag, v...); }
template <typename... V> void floats(IMetadata& m, uint32_t tag, V... v) { set<float>(m, tag, v...); }
template <typename... V> void longs(IMetadata& m, uint32_t tag, V... v) { set<int64_t>(m, tag, v...); }

int camera(IMetadata& m, Sensor const& s) {
    bytes(m, 0x80005, s.rear ? 1 : 0);
    ints(m, 0xf000b, s.orientation);
    ints(m, 0xf0012, s.orientation);
    bytes(m, 0x150000, 0);              // "limited": no manual control
    ints(m, 0x170001, -1);              // how fast settings act: unknown
    bytes(m, 0x50000, s.rear ? 1 : 0);  // flash
    return 0;
}

int lens(IMetadata& m, Sensor const& s) {
    floats(m, 0x90000, s.aperture);
    floats(m, 0x90002, s.focal);
    if (s.rear) floats(m, 0x90005, 10); // closest focus, 1/m
    return 0;
}

// How the sensor sends pictures in one of its modes
IMetadata mode(int number, int width, int height, Sensor const& s) {
    IMetadata m;
    longs(m, 0xe001a, 33000000);        // time from the first to the last line
    ints(m, 0xf000e, number);
    ints(m, 0xf000f, 30);
    set<MSize>(m, 0xf0010, MSize{width, height});
    set<MRect>(m, 0xf0011, MRect{{0, 0}, {s.width, s.height}});
    return m;
}

int sensor(IMetadata& m, Sensor const& s) {
    set<MRect>(m, 0xf0000, MRect{{0, 0}, {s.width, s.height}});
    ints(m, 0xf0001, 100, 1600);
    bytes(m, 0xf0002, s.colors);
    longs(m, 0xf0003, 100000, 200000000);
    longs(m, 0xf0004, 250000000);
    floats(m, 0xf0005, s.width * s.pixel_um / 1000, s.height * s.pixel_um / 1000);
    set<MSize>(m, 0xf0006, MSize{s.width, s.height});
    ints(m, 0xf000a, 0, 0, s.width, s.height);
    ints(m, 0xf000b, s.orientation);
    set<IMetadata>(m, 0xf000c, mode(1, s.preview_width, s.preview_height, s), mode(2, s.width, s.height, s),
                   mode(3, s.width, s.height, s));
    return 0;
}

int scaler(IMetadata& m, Sensor const& s) {
    IMetadata::IEntry photos(0xd0003), configs(0xd000a), frames(0xd000b), stalls(0xd000c);
    auto add = [&](int format, MSize const& z, int64_t stall) {
        int const stream[] = {format, z.w, z.h, 0};
        for (int const& v : stream) configs.push_back(v, Type2Type<int32_t>());
        int64_t const line[] = {format, z.w, z.h, 33333333, format, z.w, z.h, stall};  // ns
        for (int i = 0; i < 8; i++) (i < 4 ? frames : stalls).push_back(line[i], Type2Type<int64_t>());
    };
    for (MSize const& z : kPhotos) {
        if (z.w > s.width || z.h > s.height) continue;
        photos.push_back(z, Type2Type<MSize>());
        add(kJpeg, z, 300000000);
    }
    int const formats[] = {kYuv, kPrivate};
    for (int format : formats)
        for (MSize const& z : kStreams)
            if (z.w <= s.width && z.h <= s.height) add(format, z, 0);
    m.update(0xd0003, photos);
    m.update(0xd000a, configs);
    m.update(0xd000b, frames);
    m.update(0xd000c, stalls);
    set<MSize>(m, 0x70007, MSize{0, 0}, MSize{160, 128}, MSize{256, 192});
    ints(m, 0x70008, s.width * s.height * 3 / 2);
    floats(m, 0xd0004, 4);              // digital zoom
    return 0;
}

int control(IMetadata& m, Sensor const& s) {
    bytes(m, 0x10024, 1);               // exposure and white balance can be held
    bytes(m, 0x10025, 1);
    bytes(m, 0x10026, 0, 1);
    ints(m, 0x1001c, 1, 0, s.rear ? 1 : 0);  // areas for exposure, white balance, focus
    bytes(m, 0x100002, 1);
    bytes(m, 0x130005, 1, 2);
    bytes(m, 0x120006, 0);
    bytes(m, 0x120007, 0);
    return 0;
}

int request(IMetadata& m, Sensor const&) {
    bytes(m, 0xc000c, 0);               // what every camera can do; no manual control, no raw pictures
    ints(m, 0xc0006, 0, 2, 1);          // streams at a time: raw, screen/video/apps, photo
    return 0;
}

// The settings an app starts from
int defaults(IMetadata& m, Sensor const& s) {
    floats(m, 0x80000, s.aperture);
    floats(m, 0x80002, s.focal);
    set<MRect>(m, 0xd0000, MRect{{0, 0}, {s.width, s.height}});
    set<MSize>(m, 0x70006, MSize{160, 128});
    ints(m, 0xe0018, 0);                // no test pattern
    if (!s.rear) bytes(m, 0x10007, 0);  // no autofocus
    return 0;
}
}  // namespace

#define DESCRIBE(NAME, TWIN, S)                                                                                     \
    int STATIC(CAMERA, NAME)(IMetadata& m, void const* i) { STATIC(CAMERA, TWIN)(m, i); return camera(m, S); }      \
    int STATIC(LENS, NAME)(IMetadata& m, void const* i) { STATIC(LENS, TWIN)(m, i); return lens(m, S); }            \
    int STATIC(SENSOR, NAME)(IMetadata& m, void const* i) { STATIC(SENSOR, TWIN)(m, i); return sensor(m, S); }      \
    int STATIC(TUNING_3A, NAME)(IMetadata& m, void const* i) { STATIC(TUNING_3A, TWIN)(m, i); return control(m, S); } \
    int STATIC(FLASHLIGHT, NAME)(IMetadata& m, void const* i) { STATIC(FLASHLIGHT, TWIN)(m, i); return 0; }         \
    int STATIC(SCALER, NAME)(IMetadata& m, void const* i) { STATIC(SCALER, TWIN)(m, i); return scaler(m, S); }      \
    int STATIC(FEATURE, NAME)(IMetadata& m, void const* i) { return STATIC(FEATURE, TWIN)(m, i); }                  \
    int STATIC(REQUEST, NAME)(IMetadata& m, void const* i) { STATIC(REQUEST, TWIN)(m, i); return request(m, S); }   \
    int DEFAULTS(NAME)(IMetadata& m, int purpose) {                                                                 \
        int r = DEFAULTS(TWIN)(m, purpose);                                                                         \
        return r ? r : defaults(m, S);                                                                              \
    }
DESCRIBE(HI843S, IMX219, kRear)
DESCRIBE(SP2509, OV2680, kFront)

// MediaTek's description for all cameras says "rear camera with flash". libcam.metadataprovider.so takes it only if the
// functions above return something else than 0, but libcam.halsensor.so if they do return 0. It finds this one first.
int constructCustStaticMetadata_DEVICE_CAMERA_COMMON(IMetadata&, void const*) { return 1; }

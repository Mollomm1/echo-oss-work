# LineageOS 20 for the ECHO Moon: packages and files
$(call inherit-product, frameworks/native/build/phone-xhdpi-2048-dalvik-heap.mk)

PRODUCT_SHIPPING_API_LEVEL := 24
PRODUCT_CHARACTERISTICS := phone
PRODUCT_AAPT_CONFIG := normal
PRODUCT_AAPT_PREF_CONFIG := xhdpi

DEVICE_PACKAGE_OVERLAYS += $(LOCAL_PATH)/overlay
PRODUCT_ENFORCE_RRO_TARGETS :=

# Display
PRODUCT_PACKAGES += \
    android.hardware.graphics.allocator@2.0-impl \
    android.hardware.graphics.allocator@2.0-service \
    android.hardware.graphics.mapper@2.0-impl \
    android.hardware.graphics.composer@2.1-service \
    android.hardware.memtrack@1.0-impl \
    android.hardware.memtrack@1.0-service \
    libion

# Audio. The stock library has the structures of Android 7; ro.vendor.audio.legacy_nougat_abi tells the service about
# that (patches/hardware_interfaces.patch).
PRODUCT_PACKAGES += \
    android.hardware.audio.service \
    android.hardware.audio@6.0-impl \
    android.hardware.audio.effect@6.0-impl \
    android.hardware.bluetooth.audio@2.0-impl \
    audio.bluetooth.default \
    audio.r_submix.default \
    audio.usb.default \
    libaudio-resampler \
    libtinyalsa \
    tinymix

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/audio/audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_configuration.xml \
    $(foreach f,audio_policy_volumes default_volume_tables r_submix_audio_policy_configuration \
        usb_audio_policy_configuration bluetooth_audio_policy_configuration, \
        frameworks/av/services/audiopolicy/config/$(f).xml:$(TARGET_COPY_OUT_VENDOR)/etc/$(f).xml) \
    frameworks/av/media/libeffects/data/audio_effects.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_effects.xml

# Bluetooth, Wi-Fi, GPS
PRODUCT_PACKAGES += \
    android.hardware.bluetooth@1.0-impl \
    android.hardware.bluetooth@1.0-service \
    android.hardware.gnss@1.0-impl \
    android.hardware.gnss@1.0-service \
    hostapd \
    wpa_supplicant

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/wifi/wpa_supplicant.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/wpa_supplicant.conf \
    $(LOCAL_PATH)/configs/wifi/wpa_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/wpa_supplicant_overlay.conf \
    $(LOCAL_PATH)/configs/wifi/p2p_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/p2p_supplicant_overlay.conf

# Camera and media
PRODUCT_PACKAGES += \
    android.hardware.camera.provider@2.4-impl \
    android.hardware.camera.provider@2.4-service

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/mediacodec.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediacodec.policy \
    $(LOCAL_PATH)/configs/mediaswcodec.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediaswcodec.policy \
    $(LOCAL_PATH)/configs/media_codecs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs.xml \
    $(LOCAL_PATH)/configs/media_profiles_V1_0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_profiles_V1_0.xml

# Android 13 only starts the Bluetooth profiles named here
PRODUCT_SYSTEM_PROPERTIES += $(foreach p, \
    a2dp.source asha.central avrcp.target bas.client gatt hfp.ag hid.device hid.host map.server opp pan.nap pan.panu \
    pbap.server, bluetooth.profile.$(p).enabled=true)

# Everything else
PRODUCT_PACKAGES += \
    charger \
    android.hardware.drm@1.0-impl \
    android.hardware.drm@1.0-service \
    android.hardware.drm@1.4-service.clearkey \
    android.hardware.gatekeeper@1.0-impl \
    android.hardware.gatekeeper@1.0-service \
    android.hardware.health@2.1-impl \
    android.hardware.health@2.1-service \
    android.hardware.keymaster@3.0-impl \
    android.hardware.keymaster@3.0-service \
    android.hardware.light@2.0-impl \
    android.hardware.light@2.0-service \
    lights.echo.default \
    android.hardware.sensors@1.0-impl \
    android.hardware.sensors@1.0-service \
    android.hardware.thermal@2.0-service.echo \
    android.hardware.usb@1.0-service \
    android.hardware.vibrator@1.0-impl \
    android.hardware.vibrator@1.0-service

# Hardware features. Stock also announces a gyroscope, but there is none.
PRODUCT_COPY_FILES += $(foreach f, \
    handheld_core_hardware \
    android.hardware.audio.low_latency \
    android.hardware.bluetooth \
    android.hardware.bluetooth_le \
    android.hardware.camera.flash-autofocus \
    android.hardware.camera.front \
    android.hardware.location.gps \
    android.hardware.sensor.accelerometer \
    android.hardware.sensor.light \
    android.hardware.sensor.proximity \
    android.hardware.touchscreen.multitouch.jazzhand \
    android.hardware.usb.accessory \
    android.hardware.usb.host \
    android.hardware.wifi \
    android.hardware.wifi.direct \
    android.software.midi, \
    frameworks/native/data/etc/$(f).xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/$(f).xml) \
    $(LOCAL_PATH)/configs/no_compass.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/no_compass.xml

# Startup files
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/rootdir/fstab.mt6735:$(TARGET_COPY_OUT_RAMDISK)/fstab.mt6735 \
    $(LOCAL_PATH)/rootdir/fstab.mt6735:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.mt6735 \
    $(LOCAL_PATH)/rootdir/ueventd.rc:$(TARGET_COPY_OUT_VENDOR)/ueventd.rc \
    $(LOCAL_PATH)/rootdir/clean_media.sh:$(TARGET_COPY_OUT_VENDOR)/bin/clean_media.sh \
    $(foreach f,init.mt6735.rc init.mt6735.usb.rc,\
        $(LOCAL_PATH)/rootdir/$(f):$(TARGET_COPY_OUT_VENDOR)/etc/init/hw/$(f))

# Test builds go back to the bootloader when Android does not start; debug/test.prop makes them silent
ifeq ($(ECHO_TEST_BUILD),true)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/debug/echo_watch.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/echo_watch.rc \
    $(LOCAL_PATH)/debug/echo_watch.sh:$(TARGET_COPY_OUT_VENDOR)/bin/echo_watch.sh
endif

# Stock files, generated by scripts/extract_blobs18.py
$(call inherit-product, vendor/echo/V4701_FR1/V4701_FR1-vendor.mk)

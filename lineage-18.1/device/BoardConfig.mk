# LineageOS 18.1 for the ECHO Moon (V4701_FR1), MediaTek MT6737M, stock Android 7.0
DEVICE_PATH := device/echo/V4701_FR1

# Platform
TARGET_BOARD_PLATFORM := mt6737m
TARGET_BOOTLOADER_BOARD_NAME := mt6735
TARGET_NO_BOOTLOADER := true
TARGET_OTA_ASSERT_DEVICE := V4701_FR1
TARGET_RELEASETOOLS_EXTENSIONS := device/echo/V4701_FR1

# Architecture
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := cortex-a53
TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv8-a
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := cortex-a53

# There is no vendor partition: the files live in /system/vendor. The stock files are copied as they are.
TARGET_COPY_OUT_VENDOR := system/vendor
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
BUILD_BROKEN_DUP_RULES := true

# Kernel: our 3.18.41 build (see KERNEL.md), offsets as in the stock boot image
TARGET_KERNEL_ARCH := arm64
TARGET_PREBUILT_KERNEL := vendor/echo/V4701_FR1/Image.gz-dtb
BOARD_KERNEL_IMAGE_NAME := Image.gz-dtb
BOARD_KERNEL_CMDLINE := bootopt=64S3,32N2,64N2
BOARD_KERNEL_BASE := 0x40000000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_MKBOOTIMG_ARGS := --kernel_offset 0x00080000 --ramdisk_offset 0x04000000 \
    --second_offset 0x00f00000 --tags_offset 0x0e000000

# Partitions (from the GPT)
BOARD_BOOTIMAGE_PARTITION_SIZE := 16777216
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 16777216
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 3355443200
BOARD_CACHEIMAGE_PARTITION_SIZE := 419430400
BOARD_USERDATAIMAGE_PARTITION_SIZE := 11785469952
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_FLASH_BLOCK_SIZE := 131072
TARGET_USERIMAGES_USE_EXT4 := true
BOARD_ROOT_EXTRA_FOLDERS := protect_f protect_s nvdata

# The phone uses TWRP. An Android 11 recovery would not fit into its partition either.
TARGET_NO_RECOVERY := true
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/fstab.mt6735

# Display
TARGET_USES_HWC2 := true
TARGET_FORCE_HWC_FOR_VIRTUAL_DISPLAYS := true
NUM_FRAMEBUFFER_SURFACE_BUFFERS := 3
TARGET_RUNNING_WITHOUT_SYNC_FRAMEWORK := true

# Camera, audio, Bluetooth
TARGET_HAS_LEGACY_CAMERA_HAL1 := true
USE_XML_AUDIO_POLICY_CONF := 1
BOARD_HAVE_BLUETOOTH := true

# Wi-Fi
WPA_SUPPLICANT_VERSION := VER_0_8_X
BOARD_WPA_SUPPLICANT_DRIVER := NL80211
BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_echo
BOARD_HOSTAPD_DRIVER := NL80211
WIFI_HIDL_UNIFIED_SUPPLICANT_SERVICE_RC_ENTRY := true

# HIDL services
DEVICE_MANIFEST_FILE := $(DEVICE_PATH)/manifest.xml
# the camera service runs in mediaserver, so nothing else declares it
DEVICE_FRAMEWORK_MANIFEST_FILE := $(DEVICE_PATH)/framework_manifest.xml
# Without this, every lookup of a driver version that does not exist waits for
# one second: at every app start, and at every touch (button light), which
# turned taps into long presses.
PRODUCT_ENFORCE_VINTF_MANIFEST_OVERRIDE := true

# The stock programs, and the services that load stock drivers, are treated like programs for Android 7: later
# versions stop a program for mistakes that were tolerated then (mnld destroys a mutex twice).
STOCK_PROGRAMS := $(addprefix stock7/, fuelgauged mnld nvram_agent_binder nvram_daemon pq teei_daemon thermal_manager \
    thermald wmt_launcher wmt_loader)
STOCK_PROGRAMS += $(addprefix hw/android.hardware., audio.service bluetooth@1.0-service camera.provider@2.4-service \
    gatekeeper@1.0-service gnss@1.0-service graphics.allocator@2.0-service graphics.composer@2.1-service \
    keymaster@3.0-service light@2.0-service media.omx@1.0-service memtrack@1.0-service sensors@1.0-service \
    vibrator@1.0-service)
TARGET_PROCESS_SDK_VERSION_OVERRIDE := $(patsubst %, /system/vendor/bin/%=24, $(STOCK_PROGRAMS))

# SELinux
BOARD_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy

# without this, vendor.prop is ignored
BOARD_PROPERTY_OVERRIDES_SPLIT_ENABLED := true
TARGET_VENDOR_PROP := $(DEVICE_PATH)/vendor.prop $(if $(filter true,$(ECHO_TEST_BUILD)),$(DEVICE_PATH)/debug/test.prop)

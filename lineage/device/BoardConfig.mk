# LineageOS 14.1 for the ECHO Moon (V4701_FR1), MediaTek MT6737M, stock Android 7.0
DEVICE_PATH := device/echo/V4701_FR1
MTK_COMMON_PATH := device/mediatek/common

# Platform
TARGET_BOARD_PLATFORM := mt6737m
TARGET_BOOTLOADER_BOARD_NAME := mt6735
TARGET_NO_BOOTLOADER := true
TARGET_NO_FACTORYIMAGE := true
BOARD_USES_MTK_HARDWARE := true
TARGET_OTA_ASSERT_DEVICE := V4701_FR1

# Architecture
TARGET_CPU_SMP := true
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := cortex-a53
TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv7-a-neon
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := cortex-a53
TARGET_USES_64_BIT_BINDER := true
# the stock audio libraries rely on memcpy tolerating overlaps
TARGET_CPU_MEMCPY_OPT_DISABLE := true

# Kernel: our 3.18.41 build (see KERNEL.md), offsets as in the stock boot image
TARGET_KERNEL_ARCH := arm64
TARGET_PREBUILT_KERNEL := vendor/echo/V4701_FR1/Image.gz-dtb
BOARD_KERNEL_CMDLINE := bootopt=64S3,32N2,64N2 androidboot.selinux=permissive
BOARD_KERNEL_BASE := 0x40000000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_MKBOOTIMG_ARGS := --kernel_offset 0x00080000 --ramdisk_offset 0x04000000 \
    --second_offset 0x00f00000 --tags_offset 0x0e000000
# the build expects this directory even without kernel sources
$(shell mkdir -p $(OUT_DIR)/target/product/V4701_FR1/obj/KERNEL_OBJ/usr)

# Partitions (from the GPT)
BOARD_BOOTIMAGE_PARTITION_SIZE := 16777216
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 16777216
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 3355443200
BOARD_CACHEIMAGE_PARTITION_SIZE := 419430400
BOARD_USERDATAIMAGE_PARTITION_SIZE := 11785469952
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_FLASH_BLOCK_SIZE := 131072
TARGET_USERIMAGES_USE_EXT4 := true
BOARD_HAS_LARGE_FILESYSTEM := true

# Recovery (the phone uses TWRP, this one is only built along)
BOARD_HAS_NO_SELECT_BUTTON := true
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/fstab.mt6735

# Display
TARGET_SCREEN_WIDTH := 720
TARGET_SCREEN_HEIGHT := 1280
USE_OPENGL_RENDERER := true
TARGET_FORCE_HWC_FOR_VIRTUAL_DISPLAYS := true
NUM_FRAMEBUFFER_SURFACE_BUFFERS := 3
TARGET_RUNNING_WITHOUT_SYNC_FRAMEWORK := true
TARGET_BOOTANIMATION_MULTITHREAD_DECODE := true
BACKLIGHT_PATH := /sys/class/leds/lcd-backlight/brightness

# Hardware classes and libraries
BOARD_USES_CYANOGEN_HARDWARE := true
BOARD_HARDWARE_CLASS := $(MTK_COMMON_PATH)/cmhw
BOARD_RIL_CLASS := ../../../$(MTK_COMMON_PATH)/ril
BOARD_SECCOMP_POLICY := $(MTK_COMMON_PATH)/seccomp
BOARD_SEPOLICY_DIRS := $(MTK_COMMON_PATH)/sepolicy
TARGET_PROVIDES_LIBLIGHT := true
# LineageOS's charger library plus a correction of the battery voltage
WITH_CM_CHARGER := false
BOARD_HAL_STATIC_LIBRARIES := libhealthd.V4701_FR1
BOARD_HAVE_BLUETOOTH := true
# camera, media and their libraries come from the stock system
USE_CAMERA_STUB := true

# Wi-Fi
WPA_SUPPLICANT_VERSION := VER_0_8_X
BOARD_HOSTAPD_DRIVER := NL80211
BOARD_HOSTAPD_PRIVATE_LIB := lib_driver_cmd_mt66xx
BOARD_WPA_SUPPLICANT_DRIVER := NL80211
BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_mt66xx
WIFI_DRIVER_FW_PATH_PARAM := /dev/wmtWifi
WIFI_DRIVER_FW_PATH_AP := AP
WIFI_DRIVER_FW_PATH_STA := STA
WIFI_DRIVER_FW_PATH_P2P := P2P

TARGET_SYSTEM_PROP := $(DEVICE_PATH)/system.prop

# Symbols the stock libraries expect and LineageOS does not have
LINKER_FORCED_SHIM_LIBS := /system/lib/libandroid_runtime.so|libshim_camera.so:/system/lib64/libandroid_runtime.so|libshim_camera.so:/system/lib/libnetutils.so|libshim_ifc.so:/system/lib64/libnetutils.so|libshim_ifc.so:/system/lib/libui.so|libshim_ui.so:/system/lib64/libui.so|libshim_ui.so:/system/lib/libgui.so|libshim_dumptunnel.so:/system/lib64/libgui.so|libshim_dumptunnel.so

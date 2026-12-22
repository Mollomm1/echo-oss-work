LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)
LOCAL_MODULE := libhealthd.V4701_FR1
LOCAL_SRC_FILES := healthd_board_V4701_FR1.cpp
LOCAL_CFLAGS := -Werror -DHEALTHD_BACKLIGHT_PATH=\"$(BACKLIGHT_PATH)\"
LOCAL_C_INCLUDES := system/core/healthd/include bootable/recovery vendor/cm/charger
include $(BUILD_STATIC_LIBRARY)

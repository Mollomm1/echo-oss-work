LOCAL_PATH := $(call my-dir)
ifeq ($(TARGET_DEVICE),V4701_FR1)
include $(call all-makefiles-under,$(LOCAL_PATH))
endif

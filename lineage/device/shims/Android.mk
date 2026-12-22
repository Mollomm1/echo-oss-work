LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)
LOCAL_MODULE := libshim_camera
LOCAL_MODULE_TAGS := optional
LOCAL_SRC_FILES := CameraMetadata.cpp
LOCAL_SHARED_LIBRARIES := libcamera_client libcamera_metadata libutils liblog
LOCAL_C_INCLUDES := frameworks/av/include system/media/camera/include system/media/private/camera/include
LOCAL_CFLAGS := -Wall -Werror -Wno-unused-parameter
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libshim_dumptunnel
LOCAL_MODULE_TAGS := optional
LOCAL_SRC_FILES := IDumpTunnel.cpp
LOCAL_SHARED_LIBRARIES := libbinder libutils
LOCAL_CFLAGS := -Wall -Werror
include $(BUILD_SHARED_LIBRARY)

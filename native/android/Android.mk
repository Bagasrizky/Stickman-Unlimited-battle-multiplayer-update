LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)

LOCAL_MODULE := native_http
LOCAL_MODULE_FILENAME := native_http

LOCAL_CPPFLAGS := -std=c++11 -fvisibility=hidden
LOCAL_C_INCLUDES := \
    $(LOCAL_PATH) \
    $(LOCAL_PATH)/../../../../src \
    $(LOCAL_PATH)/../../../../src/common

LOCAL_SRC_FILES := native_http.cpp
LOCAL_SHARED_LIBRARIES := liblove

include $(BUILD_SHARED_LIBRARY)

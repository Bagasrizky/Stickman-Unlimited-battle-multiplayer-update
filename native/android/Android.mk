LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)

LOCAL_MODULE := native_http_c
LOCAL_MODULE_FILENAME := native_http_c

LOCAL_CPPFLAGS := -std=c++11 -fvisibility=hidden
LOCAL_C_INCLUDES := \
    $(LOCAL_PATH)/../../SDL2/include \
    $(LOCAL_PATH)/../../LuaJIT-2.1/src

LOCAL_SRC_FILES := native_http.cpp
LOCAL_SHARED_LIBRARIES := liblove

include $(BUILD_SHARED_LIBRARY)

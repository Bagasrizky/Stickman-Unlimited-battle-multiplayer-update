LOCAL_PATH := $(call my-dir)

# Prebuilt static dependencies are staged by build-android-arm64.sh / CI.
include $(CLEAR_VARS)
LOCAL_MODULE := webrtc_crypto
LOCAL_SRC_FILES := prebuilt/arm64-v8a/libcrypto.a
include $(PREBUILT_STATIC_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := webrtc_ssl
LOCAL_SRC_FILES := prebuilt/arm64-v8a/libssl.a
include $(PREBUILT_STATIC_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := webrtc_usrsctp
LOCAL_SRC_FILES := prebuilt/arm64-v8a/libusrsctp.a
include $(PREBUILT_STATIC_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := webrtc_juice
LOCAL_SRC_FILES := prebuilt/arm64-v8a/libjuice.a
include $(PREBUILT_STATIC_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := webrtc_datachannel
LOCAL_SRC_FILES := prebuilt/arm64-v8a/libdatachannel.a
include $(PREBUILT_STATIC_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := webrtc_native
# Android NDK treats LOCAL_MODULE_FILENAME as the literal output basename.
# Keep the conventional lib*.so name so LÖVE's Lua require("webrtc_native")
# can dlopen the packaged native library.
LOCAL_MODULE_FILENAME := libwebrtc_native
LOCAL_SRC_FILES := webrtc_native.cpp stdio_compat.cpp
LOCAL_CPPFLAGS += -std=c++17 -fexceptions -frtti -DRTC_STATIC -DRTC_ENABLE_MEDIA=0 -DRTC_ENABLE_WEBSOCKET=0
LOCAL_C_INCLUDES += $(LOCAL_PATH)/include $(LOCAL_PATH)/luajit
LOCAL_STATIC_LIBRARIES := webrtc_datachannel webrtc_usrsctp webrtc_juice webrtc_ssl webrtc_crypto
LOCAL_SHARED_LIBRARIES := love
LOCAL_LDLIBS += -llog -landroid -lz -ldl -lm
include $(BUILD_SHARED_LIBRARY)

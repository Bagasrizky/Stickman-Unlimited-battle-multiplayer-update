# Android native HTTPS module

The Android Java worker lives in `src/java/org/love2d/nativehttp/NativeHttp.java`.
The LÖVE 11.5 third-party module root is this directory when copied to
`love/src/jni/lua-modules/native_http`.

## Current bridge API

The new `native_http.cpp` is the JNI/Lua C bridge. It resolves
`org.love2d.nativehttp.NativeHttp` through the active Activity's class loader,
then calls the Java helper on the Lua/LÖVE thread. It does not use
`FindClass` for the application class.

The low-level module is named `native_http_c` and currently exposes:

- `start(id, method, httpsUrl, bodyJsonString) -> accepted, reason`
- `poll() -> completionJsonString`
- `cancel(id) -> boolean`
- `close()`

This is deliberately a low-level bridge. It is **not yet drop-in compatible**
with `online_native_http_driver.lua`: that adapter expects a Lua table for the
request body and an array of Lua event tables from `poll()`. A Lua JSON
serialization/deserialization wrapper is still required.

## Build integration

- `Android.mk` builds the module as `native_http.so`.
- `java.txt` points to `src/java`.
- Copy the complete `native/android` directory to the LÖVE 11.5 module path.
- Ensure the Android shrinker keeps
  `org.love2d.nativehttp.NativeHttp` and its public static methods; JNI invokes
  the class by a string name.
- The module links against `liblove`, following the upstream LÖVE third-party
  module pattern.

## Verification status

No Android NDK build, APK build, emulator run, or device test has been performed.
The C++ source must still be compiled against the exact pinned LÖVE 11.5 tree.

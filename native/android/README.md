# Android native HTTPS module

This directory is a LÖVE 11.5 third-party module source tree. Copy it to
`love/src/jni/lua-modules/native_http_c` (the folder name must match
`LOCAL_MODULE_FILENAME`).

## Lua module stack

- Native shared module: `native_http_c` (JNI bridge in `native_http.cpp`).
- Lua wrapper: repository root `native_http.lua`, which converts JSON strings
  to/from Lua tables.
- JSON codec: repository root `online_json.lua`.
- Bootstrap: `online_android_http.lua`, which returns the dot-call driver
  expected by `online_http_queue.lua`.

The unique `native_http_c` name is intentional: it prevents the native shared
module from colliding with the Lua file named `native_http.lua`.

## Native API

- `start(id, method, httpsUrl, bodyJsonString) -> accepted, reason`
- `poll() -> completionJsonString`
- `cancel(id) -> boolean`
- `close()`

The Java worker performs bounded HTTPS requests off the LÖVE thread. It
requires HTTPS, keeps Android's normal TLS certificate and hostname checks,
disables redirects, bounds request/response bodies, and returns completions
for Lua-thread polling. It does not call Lua/JNI from worker threads.

## Build integration

- `Android.mk` builds `native_http_c.so`.
- `java.txt` points to `src/java`.
- Merge `proguard-rules.pro` into the Android app's shrinker rules so JNI
  methods are not renamed or removed.
- The module links against `liblove` and uses the LÖVE 11.5 third-party Lua
  module integration path.
- Ensure the Android app has the normal INTERNET permission.

## Verification boundary

The Lua JSON codec and wrapper have GitHub Actions tests. The C++ JNI bridge
and Java worker have **not** been compiled against a pinned LÖVE 11.5 Android
tree, built into an APK, or run on an emulator/device. The native bridge is
therefore an implementation candidate, not a verified Android transport yet.

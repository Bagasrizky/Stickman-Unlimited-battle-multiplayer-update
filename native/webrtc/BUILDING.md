# Building `webrtc_native`

This folder builds the LuaJIT C module. It does not download or silently substitute native dependencies. Supply an installed, pinned libdatachannel v0.25.0 build and the LuaJIT headers/library matching the LÖVE runtime.

## Host build

```sh
export LIBDATACHANNEL_ROOT=/absolute/path/to/libdatachannel-install
export LUAJIT_ROOT=/absolute/path/to/luajit-install
./build.sh
```

The output is `dist/webrtc_native.so` on Linux. It is specific to the OS, CPU and LuaJIT ABI used to build it; it is not an Android binary.

## Android build boundary

For Android, configure CMake using the Android NDK toolchain file and a libdatachannel build made with the same NDK, ABI, API level, STL and TLS configuration. Build each ABI separately (arm64-v8a first).

```sh
cmake -S . -B build-android-arm64 -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-23 \
  -DCMAKE_BUILD_TYPE=Release \
  -DLIBDATACHANNEL_ROOT=/absolute/path/to/android-arm64/libdatachannel \
  -DLUAJIT_ROOT=/absolute/path/to/android-arm64/luajit
cmake --build build-android-arm64 --parallel
```

`LUAJIT_ROOT` must point to a LuaJIT build for Android arm64-v8a, not host LuaJIT. The resulting shared library must be linked into the matching LÖVE Android build as a third-party Lua C module. A plain `.love` archive cannot install a native library into the LÖVE APK.

## Smoke test

With the built module and dependent shared libraries available to the runtime, run:

```sh
luajit tests/native_module_smoke.lua
```

This verifies loading and the Lua API surface only. It does not verify SDP/ICE negotiation, NAT traversal, DataChannel exchange, Android lifecycle behavior, or gameplay.

## Constraints

- Use libdatachannel v0.25.0 and the exact submodule revisions in `docs/libdatachannel_dependency.md`.
- Link against LuaJIT, not an arbitrary Lua 5.4 runtime. The source uses the Lua 5.1/LuaJIT C API.
- STUN URIs only. Do not add TURN, proxy, relay, VPN, or alternate gameplay transport.
- Keep the module name `webrtc_native` to match `require("webrtc_native")`.

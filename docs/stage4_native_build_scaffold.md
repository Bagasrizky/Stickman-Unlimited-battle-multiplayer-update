# Stage 4 — native WebRTC build scaffold and verification gate

## Delivered in this stage

- Added `native/webrtc/CMakeLists.txt` to build the existing C++ bridge as the LuaJIT module `webrtc_native`.
- Added `native/webrtc/build.sh` for reproducible host builds when the exact native dependencies are supplied.
- Added `native/webrtc/BUILDING.md` with host and Android NDK build boundaries.
- Added `tests/native_module_smoke.lua` to verify module loading and the expected Lua API surface.
- Kept the dependency pin at libdatachannel v0.25.0 and retained the STUN-only/no-relay policy.

## Validation performed here

- CMake parsed the project and identified the C/C++ toolchain.
- CMake then stopped at the explicit dependency gate because this build environment has no libdatachannel headers/library.
- This environment also has no LuaJIT headers/library and no Android NDK.
- The container cannot resolve external hosts, so the pinned native dependencies and Android toolchain cannot be fetched here.

Therefore **the C++ bridge has not been compiled**. The smoke test has not been run, and no `.so` or Android APK is produced by this stage. This is intentionally recorded as a blocked native-build gate rather than reported as a successful build.

## Remaining acceptance tests

1. Build libdatachannel v0.25.0 and LuaJIT for the exact target ABI.
2. Compile and load `webrtc_native` in the matching LÖVE runtime.
3. Run the native module smoke test.
4. Connect two devices on different networks using manual offer/answer/ICE exchange with STUN-only ICE.
5. Verify direct DataChannel open, bidirectional payload exchange, repeated close/rejoin, and no callback lifetime errors.
6. Run the game protocol under combat load and verify snapshot size/latency.
7. Integrate the resulting module into a matching LÖVE Android APK and validate lifecycle behavior on device.

A `.love` archive alone cannot carry an installable Android native library into the LÖVE APK. The game should not be described as online-playable until these gates pass.

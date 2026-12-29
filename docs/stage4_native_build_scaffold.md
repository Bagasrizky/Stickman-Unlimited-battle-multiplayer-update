# Stage 4 — native WebRTC build scaffold and verification gate

## Delivered in this stage

- Added `native/webrtc/CMakeLists.txt` to build the existing C++ bridge as the LuaJIT module `webrtc_native`.
- Added `native/webrtc/build.sh` for reproducible host builds when the exact native dependencies are supplied.
- Added `native/webrtc/BUILDING.md` with host and Android NDK build boundaries.
- Added `tests/native_module_smoke.lua` to verify module loading and the expected Lua API surface.
- Kept the dependency pin at libdatachannel v0.25.0 and retained the STUN-only/no-relay policy.

## Validation performed

- GitHub Actions now builds pinned libdatachannel v0.25.0 and the LuaJIT module for Linux x86_64.
- The Linux native module load/API smoke test passes.
- The Linux two-peer loopback test passes SDP/ICE routing, DataChannel open, payload delivery, and cleanup.
- Android arm64 build automation has been added in `.github/workflows/native-webrtc-android.yml`, using LÖVE 11.5's NDK 25.2.9519653 and third-party module packaging path. Its result is tracked separately and must pass before Android compilation is called verified.

A passing Linux build is not an Android build. No Android APK or two-device runtime test is claimed by this stage.

## Remaining acceptance tests

1. Pass the new Android arm64 native build workflow.
2. Package the compiled module into a fused LÖVE 11.5 game APK.
3. Install the APK on two Android devices and verify module loading and app lifecycle.
4. Exchange manual offer/answer/ICE text between the two devices over different networks.
5. Verify direct DataChannel open, bidirectional payload exchange, repeated close/rejoin, and no callback lifetime errors.
6. Run the game protocol under match load and verify snapshot size/latency.
7. Confirm original singleplayer and LAN modes remain unchanged.

A `.love` archive alone cannot carry an installable Android native library into the LÖVE APK. The game should not be described as online-playable until these gates pass.

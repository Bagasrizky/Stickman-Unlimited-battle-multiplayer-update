# Android ARM64 native WebRTC build gate

## Target

The first Android target is `arm64-v8a`, matching the selected LÖVE 11.5 runtime and the user's Android test device. This is a native-module build gate, not yet a fused game APK or a two-device connectivity test.

## Build recipe

The GitHub Actions workflow `.github/workflows/native-webrtc-android.yml`:

1. Uses JDK 17 and Android NDK 25.2.9519653 from the LÖVE 11.5 Android tag.
2. Builds static OpenSSL 3.0.15 for Android arm64.
3. Builds pinned libdatachannel v0.25.0 and its pinned submodules for arm64-v8a, with media and WebSocket disabled. It applies the small tracked libc++ compatibility patch in `native/webrtc/patches/` to avoid an upstream braced-initializer ambiguity in `std::seed_seq` under Android libc++.
4. Stages `webrtc_native.cpp`, headers, and static dependencies as a third-party Lua C module in `love/src/jni/lua-modules/webrtc_native`.
5. Builds a signed debug APK using an isolated P2P smoke app, verifies that `libwebrtc_native.so` is packaged for `arm64-v8a`, and checks the APK retains Android internet permission.

The module links Lua symbols through LÖVE's `liblove` target, as required by the LÖVE 11.5 third-party module mechanism. It is not linked against host LuaJIT.

## Scope and limits

- This workflow builds only `arm64-v8a`; it does not claim 32-bit Android support.
- The workflow produces a signed debug APK for the isolated P2P transport smoke app. It is installable for two-device network testing, but it is not the original Stickman game APK and contains no gameplay synchronization.
- Successful compilation does not prove Android runtime loading, manual signaling UX, direct NAT traversal, or two-device gameplay.
- The next gate is to install the smoke APK on two physical Android devices, exchange manual offer/answer/ICE text, and verify bidirectional DataChannel messages on different networks. Original-game integration is a separate future stage.
- STUN-only connectivity remains best-effort. No TURN, VPN, Worker, game server, or gameplay relay is added.

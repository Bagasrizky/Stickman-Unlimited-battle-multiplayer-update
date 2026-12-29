# Native WebRTC build and validation

## Automated Linux build

The workflow `.github/workflows/native-webrtc-linux.yml` builds the pinned libdatachannel v0.25.0 source (including its submodules), compiles `webrtc_native.so` against the Ubuntu LuaJIT development ABI, verifies that the module loads, runs a two-peer loopback exchange (offer/answer/ICE, DataChannel open, payload delivery, and cleanup), and uploads the Linux x86_64 module as a short-lived workflow artifact.

This is a real native compile gate, but it is **not an Android build** and does not prove that the Android LÖVE runtime can load the module.

## Android ARM64 remains a separate target

The Android build must use the exact LÖVE 11.5 / LuaJIT ABI and Android NDK toolchain used by the game APK. A host Linux module cannot be copied into Android. The current CMake project expects a target-ABI libdatachannel and LuaJIT installation prefix. Do not reuse host libraries.

Required Android verification:
1. Build libdatachannel v0.25.0 and all pinned submodules for arm64-v8a.
2. Build or link against the LuaJIT symbols supplied by the exact LÖVE 11.5 Android build; do not link host LuaJIT.
3. Package the module and its dependent shared libraries through the LÖVE third-party Lua C module path documented in `docs/love_android_115_integration.md`.
4. Install the resulting APK and verify module load, peer creation, manual offer/answer/ICE exchange, DataChannel open, bidirectional bytes, close, and app lifecycle on two physical devices.
5. Confirm the original LAN mode remains unchanged.

## Scope

The Linux workflow is intentionally limited to native compilation and the module API smoke test. It does not use a signaling server, TURN, VPN, or gameplay relay. It does not claim Android or end-to-end multiplayer support.

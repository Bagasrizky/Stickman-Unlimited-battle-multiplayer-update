# Native WebRTC bridge implementation plan

## Runtime target\n\nThe selected native dependency is pinned to libdatachannel v0.25.0; see `docs/libdatachannel_dependency.md` for the exact source and submodule revisions.

The uploaded game is a LÖVE 11.5 Lua project. A normal `.love` archive cannot provide a WebRTC implementation by itself. The online room code therefore depends on a platform native module.

LÖVE Android 11.4+ supports third-party Lua C modules embedded into a custom Android build. For Android, the native module must be compiled into the LÖVE Android application; relying on loading an arbitrary shared library from the game's writable data directory is not a safe packaging plan.

## Required native module surface\n\nA candidate implementation is now present in `native/webrtc/webrtc_native.cpp`; its Lua host-star adapter is `online_webrtc.lua`. See `native/webrtc/README.md` for the currently exposed methods and limits. It is source-only and has not yet been compiled or linked.

The Lua-facing module must expose:

- `available() -> boolean`
- `setSignalHandler(callback)`
- `createPeer(peerId, iceServers)`
- `onSignal(peerId, type, payload)`
- `pollEvents() -> event[]`
- `sendData(peerId, encodedPacket)`
- `closePeer(peerId)`
- `closeAll()`

The module must queue native callbacks and let Lua drain them through `pollEvents()`; it must not call arbitrary Lua callbacks from a WebRTC worker thread.

## Connection policy

- Use STUN-only ICE configuration.
- Do not configure TURN servers or any gameplay relay.
- Keep signaling exchange on the existing HTTPS room service.
- Send match input and snapshots over WebRTC DataChannels only.
- If direct ICE connectivity fails, show a clear connection failure and let the player return to the room/menu. Do not silently fall back to relaying.

## Platform build boundaries

### Android

- Build against the LÖVE 11.5 Android source tree and its supported third-party Lua C module integration point at `love/src/jni/lua-modules/` (confirmed in the upstream `11.5` tag). Each module folder needs an `Android.mk`; if Java sources are required, `java.txt` identifies their source root. The module's `LOCAL_MODULE_FILENAME` must match its folder name.
- Compile the WebRTC native dependency and Lua binding for each packaged Android ABI.
- Include required Android network permissions and verify lifecycle cleanup when the app is paused, resumed, or closed.
- The original game archive does not include a LÖVE Android source tree, Android Gradle project, NDK configuration, or WebRTC native dependency. The upstream LÖVE 11.5 Android tag specifies JDK 17, Android SDK API 34, and NDK 25.2.9519653 for its build. Those build inputs are prerequisites for producing an APK with this module.

### Desktop

- Provide a separately built native Lua module for each supported desktop OS/architecture.
- The module must expose the same Lua API and event semantics as Android.
- Do not claim desktop support until each target binary is built and exercised.

## Integration gate

Do not unlock the Multiplayer menu card until all of these are true:

1. The module loads and reports available on the target platform.
2. Two devices on different networks can exchange offer/answer/ICE through the signaling service.
3. The DataChannel opens directly without TURN.
4. Both peers can exchange a test packet and close cleanly.
5. The gameplay protocol tests pass.
6. The online game-loop integration is complete and tested without changing LAN behavior.


## Selected native WebRTC dependency

Implementation target: **libdatachannel** (C++17 with its C API), subject to the build/ABI validation below.

Reasons:
- It implements WebRTC DataChannels and exposes C bindings, which gives the Lua module a stable C-facing integration boundary.
- Its upstream project lists Android and desktop operating systems among supported platforms.
- Its ICE stack supports STUN; the game will configure only STUN URLs and will not configure TURN.
- The project is MPL-2.0 from version 0.18 onward. Keep the upstream license and notices with distributed builds and pin an exact reviewed release/commit before vendoring or compiling it.

Native adapter design:
- Wrap the C API in a small C++17 module loaded by Lua as `webrtc_native`.
- Maintain one peer-connection record per remote player ID and one DataChannel per peer.
- Convert libdatachannel callbacks into a thread-safe event queue. Lua drains that queue from `pollEvents()`; callbacks must never enter Lua from native worker threads.
- Map local descriptions and ICE candidates to the existing `setSignalHandler` callback. Incoming offer/answer/ICE values are passed to the corresponding peer connection.
- Reject unknown peer IDs, malformed signal payloads, duplicate peer creation, and sends on channels that are not open.
- Disable media-track support in this game build; only DataChannels are required.
- Do not enable TURN or any fallback relay. A failed direct ICE connection must surface a clear error.

Build validation still required:
1. Pin and record the exact libdatachannel release and its submodule revisions.
2. Build a minimal native smoke test for Android arm64-v8a first, then add other Android ABIs only when verified.
3. Build and test desktop modules separately; a shared Lua API does not imply binary portability.
4. Verify C API callback ownership/lifetime, close behavior, and thread-safety under repeated room joins/leaves.
5. Confirm the LÖVE 11.5 Android module build layout against the exact checked-out source tree before adding the module.

This dependency selection is an implementation decision, not evidence that the native bridge is already built or working.

## Current status

This document is an implementation plan, not a native WebRTC implementation. The native dependency, platform builds, Android packaging project, desktop binaries, and real-device connection tests are not present in the repository yet.

# Native WebRTC bridge implementation plan

## Runtime target

The uploaded game is a LÖVE 11.5 Lua project. A normal `.love` archive cannot provide a WebRTC implementation by itself. The online room code therefore depends on a platform native module.

LÖVE Android 11.4+ supports third-party Lua C modules embedded into a custom Android build. For Android, the native module must be compiled into the LÖVE Android application; relying on loading an arbitrary shared library from the game's writable data directory is not a safe packaging plan.

## Required native module surface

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

- Build against the LÖVE 11.5 Android source tree and its supported third-party Lua C module integration point.
- Compile the WebRTC native dependency and Lua binding for each packaged Android ABI.
- Include required Android network permissions and verify lifecycle cleanup when the app is paused, resumed, or closed.
- The original game archive does not include a LÖVE Android source tree, Android Gradle project, NDK configuration, or WebRTC native dependency. Those build inputs are prerequisites for producing an APK with this module.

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

## Current status

This document is an implementation plan, not a native WebRTC implementation. The native dependency, platform builds, Android packaging project, desktop binaries, and real-device connection tests are not present in the repository yet.

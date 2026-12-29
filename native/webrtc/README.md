# Candidate native WebRTC module

`webrtc_native.cpp` is a candidate LuaJIT binding for the pinned
libdatachannel v0.25.0 C API. It is intended to be built as
`webrtc_native.so` and loaded only by the new online mode.

## Exposed API

- `available()`
- `setSignalHandler(callbackOrNil)`
- `createPeer(peerId, initiator, stunServerArray)`
- `onSignal(peerId, "offer"|"answer"|"ice", payload)`
- `pollEvents()`
- `sendData(peerId, bytes)`
- `isOpen(peerId)`
- `closePeer(peerId)`
- `closeAll()`

The C++ binding creates reliable ordered DataChannels. The host creates one
peer connection for each guest; each guest connects only to the host. Local
SDP/ICE callbacks are copied into a bounded thread-safe queue. Lua signal
callbacks are invoked only while Lua calls `pollEvents()` on the main thread.
Inbound DataChannel messages are capped at 64 KiB and the pending native event
queue is bounded.

The binding accepts only `stun:` and `stuns:` ICE server URIs. It does not
configure TURN, proxy, or a relay transport. Direct connection is best-effort;
some NAT/CGNAT/firewall combinations will fail.

## Lua adapter

`online_webrtc.lua` wraps the native module for `online_room_async.lua`.
It builds the host-star peer topology, encodes gameplay packets using
`online_json.lua`, waits for all DataChannels to open, and queues received
gameplay events for the room/game loop.

## Build status

Build scaffolding is now present in `CMakeLists.txt`, `build.sh`, and `BUILDING.md`. It expects an already-built libdatachannel v0.25.0 and LuaJIT for the exact target ABI. The native source has still not been compiled or linked: this repository does not include the native dependency outputs, LuaJIT development files, or an Android NDK build tree. The smoke test in `tests/native_module_smoke.lua` verifies only module loading and API shape. Do not treat this as a working WebRTC transport until the native build, live peer exchange, and APK/device tests pass.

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

This source has not yet been compiled or linked. The exact pinned upstream
revision and submodule commits are in `docs/libdatachannel_dependency.md`.
The libdatachannel static library and its transitive native dependencies must
be built for each Android ABI before this module can be linked into the
LÖVE 11.5 third-party Lua module directory. No Android.mk is provided yet
because the required static-library outputs and Android TLS dependency have
not been built and verified. Do not treat this as a working WebRTC transport
until native smoke tests and an APK/device test pass.

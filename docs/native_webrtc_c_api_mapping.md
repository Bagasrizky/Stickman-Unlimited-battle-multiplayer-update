# Native WebRTC C API mapping and implementation gate

This document maps the selected libdatachannel C API to the Lua bridge contract. It is a design record, not compiled native code.

## Pinned upstream API surface\n\nThe selected source is libdatachannel v0.25.0, resolved commit `af4d275e6a61ba3da7ed83dec8d2edb63f51a2bc`. Exact tag and dependency revisions are recorded in `docs/libdatachannel_dependency.md`.\n\n## Verified upstream API surface

The upstream C API is exposed by `rtc/rtc.h` and documents these operations:

| Bridge operation | libdatachannel C API |
|---|---|
| Create a peer connection | `rtcCreatePeerConnection(const rtcConfiguration *)` |
| Register local SDP callback | `rtcSetLocalDescriptionCallback` |
| Register local ICE callback | `rtcSetLocalCandidateCallback` |
| Observe connection state | `rtcSetStateChangeCallback` |
| Apply remote SDP | `rtcSetRemoteDescription` |
| Apply remote ICE candidate | `rtcAddRemoteCandidate` |
| Create reliable DataChannel | `rtcCreateDataChannel` |
| Observe incoming DataChannel | `rtcSetDataChannelCallback` |
| Observe DataChannel open/close/error/message | `rtcSetOpenCallback`, `rtcSetClosedCallback`, `rtcSetErrorCallback`, `rtcSetMessageCallback` |
| Send DataChannel bytes | `rtcSendMessage` |
| Close/delete DataChannel | `rtcClose`, `rtcDelete` |
| Close/delete peer connection | `rtcClosePeerConnection`, `rtcDeletePeerConnection` |

The upstream API documents callbacks for SDP, ICE candidates, connection state, DataChannel creation, channel state, and received messages. The native wrapper must translate those callbacks into queued events for Lua. It must not invoke Lua from libdatachannel callback threads.

## STUN-only configuration

- Populate `rtcConfiguration.iceServers` only with approved STUN URIs.
- Do not add `turn:` or `turns:` URIs.
- Do not set `proxyServer` for relay behavior.
- Do not set `iceTransportPolicy` to relay-only.
- Do not silently introduce any fallback transport.
- Surface `RTC_FAILED` / disconnected states to the Lua room layer as explicit connection events.

STUN-only is intentionally best-effort: some NAT, CGNAT, or firewall combinations will prevent a direct peer connection.

## Offer/answer and ICE event mapping

1. Create one peer connection per remote player ID.
2. Register local-description, local-candidate, and state-change callbacks immediately.
3. Create the reliable DataChannel on the offerer side; allow the remote side to receive it through the peer-connection DataChannel callback.
4. Send local SDP and ICE candidates to the existing signaling layer as separate offer/answer/ice messages.
5. On incoming offer/answer, call `rtcSetRemoteDescription` with the SDP and its type.
6. On incoming ICE, call `rtcAddRemoteCandidate` only after the remote description is available. Queue early candidates per peer until then.
7. Treat DataChannel open as the only signal that the direct gameplay transport is ready.
8. On leave or terminal error, close/delete channels and peer connections, drain/discard stale queued events, and clear peer-ID mappings.

Use the default DataChannel configuration initially: ordered and reliable. The game protocol can make a later explicit decision about multiple channels only after end-to-end tests; do not guess at a reliability mode.

## Native callback lifetime and queue rules

- Callback payload strings must be copied before the callback returns.
- Queue records must contain stable peer ID, event type, and owned payload bytes.
- Queue access must be thread-safe.
- Lua drains a bounded number/byte budget of events per frame.
- Enforce a maximum inbound message size before allocating or passing data to Lua.
- Do not delete a peer/channel from its own callback. Schedule cleanup on the native owner thread.
- libdatachannel documents that delete operations wait for scheduled callbacks to return; cleanup must respect that lifecycle.
- Do not call global cleanup while any peer connection or channel remains alive.

## HTTP/HTTPS transport is a separate unresolved adapter

The current Lua signaling client expects a transport with:

```lua
transport.request(method, absoluteHttpsUrl, body)
  -> success, statusCode, decodedJsonTable
```

The room orchestration currently calls this interface synchronously from room operations and its periodic update path. Therefore, simply plugging in a blocking HTTPS library would violate the non-blocking requirement and could freeze the LÖVE frame loop.

Before game integration, choose and implement one of these compatible approaches:
- a genuinely asynchronous native HTTP request queue with completion events polled by Lua, followed by a room-layer state-machine update; or
- a demonstrably non-blocking transport whose request calls return promptly and provide completed results without waiting for network I/O.

Do not label the existing synchronous transport interface as asynchronous. Refactor the room orchestration and its tests to an explicit request/completion state machine before attaching a transport that may block.

The LÖVE Android documentation describes third-party Lua C modules in the Android build, and the lua-https documentation describes a module integration route. That establishes a possible packaging path for HTTP support, not proof that its calls are asynchronous or suitable for the current room update loop.

## Build validation sequence

1. Pin an exact reviewed libdatachannel release and record its source/submodule revisions and license notices.
2. Build a standalone native smoke test for one target ABI.
3. Verify peer creation, offer/answer, trickled ICE, DataChannel open, byte exchange, and clean deletion.
4. Integrate the native wrapper into the exact LÖVE 11.5 Android source tree and confirm the module loads in the app.
5. Add the HTTP transport state machine and test timeout, cancellation, malformed JSON, offline, and room-close paths.
6. Repeat the native tests on each desktop target before claiming support.
7. Only then begin minimal integration into the original game's online menu/game loop. Keep `network.lua` unchanged.

## Current implementation status

A candidate native C++ LuaJIT bridge is now committed at `native/webrtc/webrtc_native.cpp`, alongside the pinned dependency record and Lua adapter. The bridge has been source-reviewed against the pinned `rtc/rtc.h` API and its DataChannel deletion call uses the common `rtcDelete(id)` function. This is not a compile or runtime verification: no Android libdatachannel build, native smoke test, LÖVE module packaging, or APK/device validation has been completed. The HTTP signaling layer is implemented as a separate asynchronous Lua/native adapter, but its Android packaging and runtime behavior also remain unverified.

# Native WebRTC bridge contract

This contract is an additive platform boundary. It does not modify the existing UDP LAN module.

## Why a native bridge is required
The original game runs on LÖVE 11.5/Lua. LÖVE does not expose a built-in WebRTC peer connection/data-channel API. The Lua game must not pretend that ordinary UDP sockets or HTTP polling are WebRTC. Android and desktop builds need a real native WebRTC implementation exposed to Lua through a small platform adapter.

## Lua-facing interface
The platform adapter should expose one module, loaded only by the new online mode:

```lua
local WebRTC = require("online.webrtc")
```

Required methods:
- `WebRTC.available() -> boolean, reason?`
- `WebRTC.createRoom() -> result`
- `WebRTC.joinRoom(code) -> result`
- `WebRTC.setReady(token, ready) -> result`
- `WebRTC.getRoomState(token) -> result`
- `WebRTC.startConnections(token) -> result`
- `WebRTC.send(peerId, bytes) -> boolean, reason?`
- `WebRTC.receive() -> array of { peerId, bytes }`
- `WebRTC.update(dt)`
- `WebRTC.leave(token)`
- `WebRTC.close()`

Results should be plain Lua tables:
- success: `{ ok = true, ... }`
- failure: `{ ok = false, error = "stable_error_code", message = "user-facing detail" }`

## Responsibilities
The native adapter owns:
- HTTPS calls to the signaling Worker.
- Secure room token storage for the current session only.
- SDP offer/answer and ICE candidate exchange through the Worker.
- STUN-only ICE configuration.
- WebRTC peer connections and reliable/unreliable data channels as selected by the gameplay protocol.
- Polling/dispatching network events without blocking the LÖVE main thread.
- Cleanup when the room closes, host leaves, app exits, or connection fails.

The Lua layer owns:
- Room/lobby presentation and ready UI.
- Player slot mapping to the existing game's player IDs.
- Host-authoritative gameplay rules and state application.
- Serialization of gameplay inputs/state.
- Clear errors when direct P2P connectivity cannot be established.

## Protocol constraints
- Four players maximum, host included.
- The host is authoritative for the match simulation.
- Gameplay data travels only over WebRTC data channels.
- The signaling Worker carries only room/lobby and SDP/ICE signaling data.
- STUN only; do not configure TURN or relay services.
- No ZeroTier, Meshnet, VPN, or other extra networking app requirement.
- No host migration. Host departure closes the room.
- A failed direct connection must show an error and allow retry; it must not silently fall back to LAN.

## Threading and safety
- Never block the LÖVE update/draw thread on HTTP or ICE negotiation.
- Bound inbound message sizes and validate message types before handing data to gameplay.
- Do not execute Lua code received from a peer.
- Treat every peer-provided field as untrusted input.
- Close peer connections and clear session tokens on leave/error.

## Compatibility requirement
The adapter is loaded only when the new online mode is selected. Existing `network.lua` and all LAN UDP calls remain unchanged. If the adapter is unavailable, online mode reports that it is unsupported on that build; local and LAN modes remain usable.

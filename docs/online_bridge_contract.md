# Online bridge contract (LÖVE 11.5)

## Separation rule

`network.lua` remains the original LAN implementation. Online room/signaling code is separate and must never call, mutate, or alias LAN state. The game must not translate `online` into `lan` or `client` mode.

## Lua responsibilities

- `online_signaling.lua` performs HTTPS room/signaling requests to the Worker.
- `online_room.lua` coordinates room state, readiness, SDP/ICE dispatch, peer synchronization, and DataChannel lifecycle.
- `online.lua` is a legacy adapter facade and is not currently wired into the game. Do not mix its adapter contract with `online_room.lua`; future integration should select one public API and remove ambiguity before wiring menu/gameplay.
- The native peer adapter is responsible only for direct WebRTC peer connections and DataChannels. It does not own room membership or send gameplay through HTTP.

## Native peer adapter required by online_room.lua

The object passed as `peerTransport` to `Room.new(baseUrl, httpTransport, peerTransport)` must provide:

- `available() -> boolean`
- `onSignal(fromPlayerId, type, payload) -> true | false, reason?` for offer/answer/ICE
- `syncPeers(players, localPlayerId, role) -> true | false, reason?`
- `startDataChannels(players, localPlayerId) -> true | false, reason?`
- `sendData(packet) -> true | false, reason?` over established WebRTC DataChannels only
- `closeAll()`

The HTTP transport passed as `httpTransport` must provide:

- `request(method, absoluteHttpsUrl, body) -> success, statusCode, decodedJsonTable`

All HTTP and ICE operations must be asynchronous or non-blocking from the LÖVE update/draw thread. If the bridge cannot guarantee this, it must queue work and return promptly.

## Network constraints

- Signaling Worker handles room membership/readiness and SDP/ICE only.
- Gameplay state/input must use WebRTC DataChannels directly between devices.
- STUN only; no TURN or relay fallback.
- Symmetric NAT, CGNAT, and restrictive firewalls can prevent direct connectivity; show a clear failure and allow retry.
- Maximum room size is four players including host.
- Host departure closes the room; no host migration.
- Never require ZeroTier, Meshnet, VPN, or another networking app.

## Current status

The Worker and Lua signaling/room orchestration modules exist. The native WebRTC peer adapter, in-game menu integration, authoritative gameplay synchronization, and packaged Android/desktop builds do not exist yet. The project is not yet playable online. Existing local and LAN code must remain unchanged.

# Room orchestration contract

`online_room.lua` coordinates the existing signaling client and a native peer transport. It is separate from the LAN `Net` object.

## Responsibilities

- Create or join a signaling room.
- Refresh room membership and readiness.
- Deliver incoming SDP/ICE messages to the native peer adapter.
- Ask the adapter to establish direct peer connections.
- Treat the host as ready automatically (matching the existing LAN lobby, where the host does not need to press Ready).
- Permit host match start only when 2–4 players are present and every joining player is ready.
- Send gameplay packets only through the native WebRTC DataChannel adapter.
- Close peer connections and leave the room cleanly.

## Native peer adapter contract

The platform bridge must expose:
- `available() -> boolean`
- `setSignalHandler(callback)`: register a callback that the native bridge invokes for locally generated offer/answer/ICE, with target room player ID and payload.
- `onSignal(fromPlayerId, "offer"|"answer"|"ice", payload)`
- `syncPeers(players, localPlayerId, role)`
- `startDataChannels(players, localPlayerId)`
- `sendData(packet)`
- `closeAll()`

The adapter must implement WebRTC peer connections and DataChannels. The callback registered through `setSignalHandler` must forward local SDP/ICE through the room signaling client; the bridge must never send SDP/ICE directly over the gameplay DataChannel. It must not use TURN, a gameplay relay, or the signaling HTTP service for match packets. Direct P2P can fail on restrictive NAT/CGNAT; the game should show an actionable connection error.

## Current limitation

This module is orchestration code, not a native WebRTC implementation. It has not yet been connected to the original menu/game loop. The signaling endpoint must also be deployed and configured before room creation can work.

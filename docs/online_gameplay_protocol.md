# Online gameplay packet protocol v1

This protocol is separate from the existing LAN protocol in `network.lua`.

## Authority

- The host owns the only authoritative simulation: physics, damage, weapons, hazards, AI, winner, score and voting decisions.
- Clients send control input and player actions to the host.
- The host broadcasts render snapshots to clients.
- Clients never send a replacement world state and never decide damage or winners.
- Signaling HTTP is never used for gameplay packets.

## DataChannel packet envelopes

All packets include:
- `version: 1`
- `matchId`: per-match random identifier (1–64 characters)
- `type`: `input` or `snapshot`
- `seq`: positive, monotonically increasing sender sequence
- `sender`: authenticated room player ID mapped to game slot 1–4

### Client input

`input` fields:
- `dx`, `dy`: finite numbers in [-1, 1]
- `skill`: boolean
- `actions`: up to four allowlisted actions (`throw`, `surrender`, `restart`, `select`, `home`, `yes`, `no`, `end_next`, `end_reselect`, `end_quit`)

The host must bind the DataChannel peer identity to the room player ID before calling the input validator. Never trust the packet's `sender` field by itself. The host rejects stale sequence numbers, invalid ranges and unknown actions.

### Host snapshot

`snapshot` fields:
- `tick`: host simulation tick
- `frame`: the plain render-frame table produced by the game snapshot builder

Clients accept snapshots only from the authenticated host peer, for the active match, with increasing sequence numbers. A snapshot is render data, not authority to send commands back to the host.

## Integration notes

- The current game frame builder already produces players, shots, rings, strikes, effects, winner, countdown, clock, score and choices.
- Online host input must be applied to the corresponding remote player inside the existing simulation loop.
- Online client rendering must use the received frame while leaving the existing LAN client branch unchanged.
- Input sampling and snapshot broadcast cadence must be implemented in the game loop only after the native WebRTC adapter exists.
- Protocol module validates packet shape and sequencing; it is not itself a WebRTC transport or a complete match integration.

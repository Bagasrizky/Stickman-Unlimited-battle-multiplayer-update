# Stage 3 — host-authoritative gameplay integration

## Gameplay architecture
- The host owns the only physics world and runs the original Stickman, weapon, hazard, arena, and combat simulation.
- Each client sends a compact input packet at approximately 30 Hz: movement axes, one-shot skill input, and a pending action.
- The host clamps movement axes, associates each packet with the DataChannel peer's assigned player slot, and applies the input to that player's existing game entity.
- The host broadcasts a frame snapshot at approximately 20 Hz over each open direct DataChannel.
- Clients do not create a physics world or run combat. They interpolate the host's player snapshots and render the host's projectiles, effects, arena clock, and winner state.
- The host handles disconnects by marking that player's input inactive and surrendering the corresponding game entity. Stale input is neutralized after 1.5 seconds; clients leave if no host snapshot arrives for 8 seconds.
- The online path uses `online` for the host and `online_client` for clients. Existing `lan` and `client` paths remain separate.

## Lobby handoff
The stage-2 lobby now passes only actually open peer slots to the host match constructor. The host sends the lobby start packet, then starts the authoritative match. Clients receive the start packet and enter the render-only online client path.

## Snapshot format
The host serializes the existing `makeFrame()` result, includes the selected map and the dynamic map metadata produced by `Maps.pack`, and limits cosmetic effects/projectile arrays before transmission. The receiver restores dynamic map metadata with `Maps.unpack` and interpolates player snapshot fields. No LAN packet format is reused or modified.

## Validation performed
- `main.lua` and `menu.lua` passed Lua 5.4 syntax compilation using the installed Lua runtime library.
- The `.love` ZIP archive passed integrity testing.
- The original `network.lua` remains byte-identical to the uploaded archive (SHA-256 `7c98c7de40bd1ca8e0826ce91e6e681433ba8c923c080133b6707448b49bbf27`).
- Stage 2's direct P2P transport and manual-signaling helpers are reused; no signaling server, Worker, VPN, TURN, or gameplay relay is introduced.

## Runtime limitation
The native `webrtc_native` module is not compiled or bundled. Consequently, device-to-device DataChannel behavior, real packet-size behavior under combat load, and Android runtime behavior have not been verified. The stage-3 game integration is present in the package, but this must not be described as a verified playable online build until the native bridge is built and tested.

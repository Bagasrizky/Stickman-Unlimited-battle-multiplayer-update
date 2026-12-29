# Stickman Unlimited Battle — Online Multiplayer Work

## Preservation boundary
The original LAN transport in `network.lua` remains separate and must not be repurposed. Online mode must use a distinct mode value and must not alter existing gameplay, menus, settings, assets, or LAN behavior except for the smallest explicit menu/game hooks required later.

## Online architecture
- Room-code lobby: six-character code, maximum four players.
- Cloudflare Worker coordinates room membership, ready state, and SDP/ICE signaling only.
- Gameplay packets must travel directly over WebRTC DataChannels.
- STUN only; no TURN or gameplay relay fallback. Some NAT/CGNAT/firewall combinations will prevent direct P2P.
- Host-authoritative match simulation; host departure closes the room, with no host migration.

## Implemented source modules in this repository
- `online.lua`: isolated online facade and lifecycle interface.
- `online_signaling.lua`: HTTPS signaling client with injected HTTP transport.
- `online_room.lua`: room orchestration, player/readiness refresh, signal dispatch, host start gate, and DataChannel send delegation.
- `server/src/worker.js`: signaling-only room service.
- `docs/`: integration boundaries and adapter contracts.

## Not yet implemented / not yet playable
- The original game ZIP and assets are still maintained separately; the re-uploaded original archive has now been inspected and documented in `docs/uploaded_source_audit.md`.
- No native Android or desktop WebRTC bridge is present.
- No deployed signaling URL is configured in the game.
- The new Lua modules are not yet wired into `menu.lua` or `main.lua`.
- No online gameplay synchronization, APK, or playable multiplayer build exists yet.

## Validation
GitHub Actions has separate regression suites for the signaling Worker and Lua online modules (protocol, signaling client, and room orchestration). The Lua suite (protocol, signaling client, and room orchestration) passed in GitHub Actions run `52436183972` for commit `ddcb0608aa8e5dc2199464aabc5b9374c6757831`. These tests do not validate the native WebRTC bridge or game integration. The original LAN implementation must remain unchanged and be regression-tested after integration.

## Original source audit
See `docs/uploaded_source_audit.md` for confirmed integration points and the preservation boundary based on the re-uploaded original source. In particular, `network.lua` is excluded from planned changes.

## Required next integration stages
1. Package a real native WebRTC implementation for LÖVE Android and desktop.
2. Supply an HTTPS/JSON transport and configure the deployed Worker endpoint.
3. Integrate a separate online lobby route into `menu.lua` with minimal changes; leave LAN screens untouched.
4. Add a separate `config.mode == "online"` gameplay path in `main.lua` and synchronize authoritative game state over DataChannels.
5. Build and test Android and desktop artifacts, then verify LAN still works.

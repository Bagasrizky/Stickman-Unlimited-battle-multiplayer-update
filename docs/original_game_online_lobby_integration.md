# Original game menu and lobby integration (stage 2)

## Scope
The stage-2 integration adds a separate serverless Multiplayer route to the original LÖVE game. It does not replace, edit, or route LAN traffic through the P2P layer. The original `network.lua` is preserved byte-for-byte.

## User flow
- Main menu -> Multiplayer -> Host Room or Join Room.
- Host creates local peer slots p2, p3, and p4 (p1 is host).
- Host copies a separate offer/ICE invitation for each slot and shares it through any ordinary chat app.
- A client chooses the slot assigned by the host, imports the invitation, exports its answer/ICE text, and returns it.
- Both sides can repeat copy/import to exchange later trickle-ICE candidates. No room-code resolver, game server, Cloudflare, VPN app, ZeroTier, Meshnet, STUN, or TURN is configured.
- When the direct DataChannel opens, the client appears in the lobby. Clients can toggle Ready; the host sees connected slots and readiness and can send the lobby start event once all connected clients are ready.
- Maximum roster is p1 through p4: four devices including host.

## Implementation
- `online_p2p_bootstrap.lua` is the direct P2P composition root.
- `online_manual_signaling.lua` validates bounded versioned copy/paste signal bundles.
- `online_webrtc.lua` routes packets to one peer or broadcasts only to currently open DataChannels. Targeted send is necessary because a host may have one connected client while other reserved slots are still empty.
- The original `menu.lua` contains the independent host/join/connect/lobby screens.
- `main.lua` forwards LÖVE text-input events to the menu for manual signaling text entry.
- The existing LAN screens and `network.lua` path remain separate.

## Validation performed
- Lua syntax load checks passed for `menu.lua`, `main.lua`, `online_json.lua`, `online_webrtc.lua`, `online_manual_signaling.lua`, and `online_p2p_bootstrap.lua`.
- JSON round-trip and manual offer/answer/ICE envelope tests passed using a mock peer adapter.
- P2P bootstrap, host peer-slot creation, targeted send, and closed-channel rejection tests passed using a mock native adapter.
- Original `network.lua` SHA-256 remained `7c98c7de40bd1ca8e0826ce91e6e681433ba8c923c080133b6707448b49bbf27`, matching the uploaded source archive.
- A stage-2 `.love` package was assembled and its ZIP structure validated.

## Not yet runtime-verified
The `.love` package does not include a compiled `webrtc_native` binary. Therefore actual WebRTC offer/answer exchange, DataChannel opening, and Android clipboard/keyboard behavior have not been tested on devices. The menu reports the missing native bridge clearly. Gameplay synchronization remains stage 3; this stage's Start button sends the lobby start event but does not enter the match.

# Serverless P2P connection plan

## User-facing requirement
Multiplayer must work without asking players to install ZeroTier, Tailscale, Meshnet, a VPN, or another companion app. The game itself owns the WebRTC connection; users copy/paste connection text through an ordinary chat app.

## Architecture
- Direct WebRTC DataChannels carry gameplay packets.
- No Cloudflare Worker, room API, dedicated game server, TURN server, or gameplay relay.
- Signaling is out-of-band: one player exports a text bundle and sends it to the other; the other imports it and returns a response bundle.
- online_manual_signaling.lua validates and applies versioned offer/answer/ICE bundles using the existing WebRTC adapter.
- LAN remains on the existing network.lua path and must not be modified.

## Short room-code limitation
A six-character room code cannot by itself connect two devices with absolutely no rendezvous service. A short code needs somewhere to be resolved into connection details. In a serverless design, the game therefore uses a generated connection bundle (long text), not a magic room code. A short label may be shown locally but is not a network address.

## Connection flow
1. Host creates a peer connection and waits until native WebRTC has produced a complete local offer, including gathered ICE candidates.
2. Host exports the offer bundle for a joining player's slot and sends the text through any ordinary messaging app.
3. Joining player imports the offer, creates an answer, waits for ICE gathering to complete, then exports the answer bundle back.
4. Host imports the answer. The DataChannel opens directly if both networks permit a direct path.
5. Repeat per remote player, up to three clients. The host remains authoritative.

The native bridge must expose an ICE-gathering-complete event (or equivalent API returning fully gathered SDP) before the UI offers a final copy action. If trickle ICE is used instead, the UI must support repeated export/import of ICE bundles until connected.

## Connectivity limits
- Without STUN, only directly reachable candidates are available; internet connections behind NAT/CGNAT will often fail.
- STUN is address discovery, not a game server or relay, but it is still an external network service. It can improve direct connectivity without relaying gameplay. If the requirement means literally no external server of any kind, STUN must also be disabled and internet reachability will be much more limited.
- No TURN means symmetric NAT, carrier-grade NAT, restrictive firewalls, and some mobile networks may prevent direct P2P. The game must report connection failure rather than silently relaying traffic.
- The manual text exchange can be large and must not be displayed as a short room code.

## Current implementation status
online_manual_signaling.lua provides the validated copy/paste envelope and delegates signaling messages to the existing WebRTC adapter. This is not yet a playable connection flow: the native WebRTC bridge still needs to be compiled and must expose offer/answer completion and ICE-gathering state; the game menu/lobby and snapshot application are still pending.

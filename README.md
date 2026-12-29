# Multiplayer implementation notes

## Online architecture
The game must keep the current UDP broadcast path exclusively for LAN. Online mode is a separate transport: room-code lobby and signaling over HTTPS, then direct WebRTC peer connections using STUN only. No TURN server is configured. The host remains authoritative for match simulation; if the host leaves, the room closes.

## Signaling service
The Cloudflare Worker in `server/src/worker.js` coordinates room creation, joining (four players maximum), ready state, and WebRTC offer/answer/ICE exchange. It does not relay game-state packets. Signaling messages are fetched by the intended peer through `/poll`.

## Known limitation and remaining integration
STUN-only WebRTC cannot traverse every NAT, carrier-grade NAT, or firewall. A direct connection may fail on some networks; there is deliberately no relay fallback. The original game is LÖVE/Lua and uses LuaSocket UDP for LAN. LÖVE has no built-in WebRTC API, so an Android/desktop native WebRTC bridge plus Lua gameplay synchronization still must be implemented before this becomes playable online. Do not present the current backend as a completed game feature.

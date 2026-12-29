# Stickman Unlimited Battle — Multiplayer Update

This repository is the working target for the online multiplayer update.

## Goals
- Preserve the existing LAN mode unchanged.
- Unlock the existing Multiplayer menu entry for internet play.
- Room creation and joining by room code.
- Lobby for up to four players, including the host, with ready states.
- Host-authoritative match state.
- Direct peer-to-peer WebRTC transport using STUN only; no TURN relay.
- A lightweight signaling service exchanges room membership and WebRTC offer/answer/ICE data only. It must not relay gameplay packets.

## Important networking limitation
STUN-only WebRTC cannot connect every pair of networks. Symmetric NATs, carrier-grade NAT, and restrictive firewalls can prevent a direct path. In those cases, players must retry using a different network; no relay fallback is included by design.

## Current status
Project source and assets still need to be imported from the original game archive before implementation can be completed. This README does not claim that online multiplayer is implemented or tested.

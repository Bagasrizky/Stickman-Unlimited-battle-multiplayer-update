# Non-regression boundary: online multiplayer addition

## Absolute compatibility rule
This project is an additive feature update. Existing game features must remain behaviorally unchanged.

Do not rewrite, replace, simplify, rename, or remove existing gameplay systems, controls, weapons, maps, characters, effects, sounds, settings, local play, LAN, or menus. Do not repurpose LAN as internet multiplayer.

If an existing file must be touched for integration, keep the diff minimal and isolate new behavior behind a new mode check. Existing paths must retain their current behavior.

## Source audit (original uploaded LÖVE 11.5 game)
- `network.lua`: current UDP broadcast LAN discovery, lobby, input and authoritative snapshots. Preserve this implementation and protocol.
- `menu.lua`: existing Multiplayer card is locked near line 157; LAN has its own card and screen flow. Add online navigation without changing LAN navigation.
- `main.lua`: game loop updates `Net.update`; multiple branches test `config.mode == "lan"` and `config.mode == "client"`. Do not globally redefine either mode. Introduce a distinct online mode and online module.
- `stickman.lua`, `weapons.lua`, `maps.lua`, `boss.lua`, `hazards.lua`, `effects.lua`, `hud.lua`, `assets.lua`, `sound.lua`, `settings.lua`: gameplay/assets systems are out of scope and must not be modified for the initial online transport work.

## Required regression checks
1. Local single-device play still follows its original path.
2. LAN discovery, joining, ready state, weapon selection, map vote, fighting, snapshots and disconnect behavior remain on the existing UDP implementation.
3. Online room creation/joining uses a separate room-code flow.
4. Online signaling is used only for SDP/ICE negotiation; gameplay packets are never sent through the signaling Worker.
5. Online gameplay uses direct WebRTC data channels (STUN only), with host-authoritative simulation and a four-player cap.
6. Host departure closes the online room. No host migration and no TURN relay fallback.
7. If the native WebRTC bridge is missing or direct connectivity fails, show a clear online connection error; never silently fall back to LAN or local play.

## Integration order
1. Keep the existing game source unchanged while building and testing the online modules independently.
2. Add the native Android/desktop WebRTC bridge and a narrow Lua adapter.
3. Add a separate online lobby flow.
4. Add online gameplay synchronization by adapting existing state serialization where possible; do not change the gameplay rules.
5. Integrate with minimal guarded edits to menu/main entry points only.
6. Run regression checks for local and LAN behavior before calling the feature complete.

## Current honest status
The signaling Worker exists, but the native WebRTC bridge and in-game integration are not implemented yet. The game is not yet playable online. This document is a compatibility constraint, not a claim that integration is finished.

# Original game integration audit

This audit is based on the uploaded original game source. It records the smallest safe integration boundary; it does not modify existing gameplay.

## Existing boundaries

- `network.lua` and the `Net` object own the current LAN implementation (UDP broadcast on port 22122).
- `menu.lua` has separate LAN routes (`lan`, `join`, `lobby`) and a locked Multiplayer card.
- `main.lua` calls `Net.update` every frame. The fight loop distinguishes the existing LAN host (`config.mode == "lan"`) from its LAN client (`config.mode == "client"`).
- `app.startFight(cfg)` creates a local authoritative simulation for modes other than the existing LAN client path. It does not yet implement an online host/client split.
- The LAN client path reads `Net.snapshot` and sends input through `Net.sendInput`; these calls must not be reused for online packets.

## Required online-only integration

1. Add a separate online menu route and room-code UI. Do not reuse the LAN lobby or IP discovery UI.
2. Add online lifecycle updates alongside, not instead of, `Net.update`.
3. Add an explicit online host path and online client snapshot path in the game loop. Keep `lan` and `client` behavior unchanged.
4. Route online host-authoritative snapshots and client inputs through WebRTC DataChannels only.
5. On host departure, close the room and return remaining peers to the menu; no host migration is specified.
6. Keep the Multiplayer card unavailable until the native WebRTC bridge, signaling endpoint configuration, and gameplay packet synchronization are all present.

## Do-not-change list

- Do not edit `network.lua` to implement online.
- Do not change the LAN card, LAN room discovery, LAN ready flow, LAN snapshot format, controls, maps, weapons, physics, assets, or existing settings.
- Do not set `config.mode = "lan"` for online sessions.
- Do not enable the Multiplayer card merely because room signaling works; signaling is not gameplay transport.

## Current blocker

The uploaded source has no native WebRTC implementation. The current Lua modules define signaling and orchestration contracts only. A working Android and desktop native bridge plus an online snapshot/input protocol are still required before the menu can safely launch an online match.

# Uploaded original game source audit

## Source inspected
The user re-uploaded the original `Stickman Unlimited Battle.zip`. It contains the complete LÖVE project, including the original assets and these Lua files:

- `menu.lua` — 529 lines
- `main.lua` — 820 lines
- `network.lua` — 336 lines
- `conf.lua` — 15 lines

The archive was inspected directly. This is the unmodified source supplied by the user.

## Preservation boundary
- `network.lua` is the existing LAN transport and is not to be edited or repurposed.
- Existing LAN menu screens and lobby remain unchanged.
- Online mode must use new, distinct mode identifiers (planned: `online` for host and `online_client` for remote peers), never `lan` or the existing LAN `client` mode.
- Existing assets, gameplay rules, weapons, maps, controls, settings, local play, and LAN behavior must remain intact.
- Do not unlock the Multiplayer menu entry while the native bridge and online game-loop path are incomplete.

## Confirmed integration points in the original source

### `menu.lua`
- Existing mode card definitions are around lines 155–158.
- The LAN card is a separate route around lines 155–156.
- The Multiplayer card is currently locked around line 157.
- Existing LAN screen routing begins around line 222.
- Existing LAN lobby and ready-state behavior is around lines 283–345.
- Existing LAN update handling is around lines 351–377.

The online lobby should be added as separate screens and callbacks. The existing LAN card, LAN screen, and LAN callbacks must not be changed.

### `main.lua`
- `app.startFight(cfg)` begins around line 133.
- LAN-specific simulation handling appears around line 232 and later.
- Existing LAN host/client branches use `config.mode == "lan"` and `config.mode == "client"`.
- The main update loop begins around line 714; `Net.update` is called around line 716.
- Existing LAN snapshot and client input paths appear around lines 724–784.

Online simulation must be a separate branch with explicit host-authoritative state and DataChannel packet handling. Do not route online packets through `Net`.

### `network.lua`
- This file is the existing LAN implementation.
- It is intentionally excluded from planned changes.

## Important implementation finding
The current repository's Lua room/signaling modules are tested as standalone modules, but the original game does not yet provide the injected HTTPS transport or native WebRTC peer adapter those modules require. The repository's generic `online.lua` facade is also not yet wired to the room orchestrator. These interfaces must be reconciled before menu integration.

## Validation status
GitHub Actions run `52436183972` completed successfully for commit `ddcb0608aa8e5dc2199464aabc5b9374c6757831`. The Lua protocol, signaling, and room-orchestration test suites passed. This does not validate native WebRTC, Android packaging, direct P2P connectivity, or gameplay synchronization.

## Next engineering gates
1. Reconcile the facade and room API so there is one authoritative online lifecycle.
2. Implement and compile the native WebRTC DataChannel adapter, plus a verified HTTPS/JSON transport.
3. Test two real devices on separate networks using STUN only.
4. Add online lobby routes to `menu.lua` without changing LAN screens.
5. Add separate online host/client simulation paths to `main.lua`, preserving existing LAN branches.
6. Run regression checks and build the target artifacts before enabling the Multiplayer card.

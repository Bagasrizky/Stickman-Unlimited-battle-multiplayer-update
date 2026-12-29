# Original Game Integration Audit

Source archive inspected: `Stickman Unlimited Battle.zip` (LÖVE 11.5 project).

## Preservation boundary

The existing LAN transport in `network.lua` is UDP broadcast on port 22122. It remains the LAN implementation and must not be repurposed for internet play.

## Confirmed integration points

- `menu.lua:157`: Multiplayer card currently has `locked = true`.
- `menu.lua:77,94,286,301,313`: several menu flows branch specifically on `choice.mode == "lan"`.
- `main.lua:71,232,304,308,317,325,353,367,370,755,775,784,804`: gameplay and lifecycle contain LAN-specific branches on `config.mode == "lan"`.
- `network.lua`: existing UDP LAN transport and state; keep its behavior intact.

## Safe implementation strategy

1. Add a separate online transport module; do not modify the existing UDP protocol.
2. Add a distinct online mode value (for example, `online`), never alias it to `lan` or `client`.
3. Keep changes to existing menu/game files limited to routing the unlocked Multiplayer card and explicit online-mode hooks.
4. Keep online lobby, room signaling, and WebRTC peer state separate from `Net`.
5. Do not claim online gameplay works until a native WebRTC bridge exists and real peer connections have been tested.

## Current status

This is an inspection record, not an implementation or playable build. The original game source has not been modified by this audit.

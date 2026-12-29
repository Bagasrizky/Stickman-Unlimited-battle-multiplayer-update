# Online bridge contract (LÖVE 11.5)

## Separation rule

`network.lua` remains the original LAN implementation. `online.lua` is a separate facade and must never call, mutate, or alias `Net` state. The game must not translate `online` into `lan` or `client` mode.

## Why a native bridge is required

The inspected source archive contains the LÖVE game Lua files and assets, but no Android Gradle project, desktop native build project, or WebRTC library. LÖVE 11.5 does not provide a built-in WebRTC peer-connection/DataChannel API. Therefore Lua-only code cannot honestly provide direct P2P gameplay. A platform bridge must be built and packaged before online play can be enabled.

## Required adapter

Call `require("online").attach(adapter)` from the platform bootstrap. The adapter is a Lua table backed by native Android/desktop code and provides:

- `available() -> boolean`
- `createRoom() -> { roomCode, playerId, players }`
- `joinRoom(roomCode) -> { roomCode, playerId, players }`
- `setReady(boolean) -> boolean`
- `sendSignal(targetPlayerId, signal)` for SDP/ICE signaling only
- `sendInput(input)` over an established WebRTC DataChannel (P2P gameplay only)
- `poll() -> event[]`
- `update(dt)`
- `leave()`

Events accepted by the Lua facade: `players`, `ready`, `playing`, `host_left`, and `closed`.

## Network constraints

- Signaling service handles room membership and SDP/ICE only.
- Gameplay state/input must use WebRTC DataChannels directly between peers.
- STUN-only means no TURN fallback. Symmetric NAT, CGNAT, and restrictive firewalls can prevent direct connection; report a clear connection failure rather than silently relaying traffic.
- Maximum room size is four players including host.
- Host departure closes the room; no host migration.

## Current status

`online.lua` is a transport facade only. It deliberately reports that the native WebRTC bridge is unavailable until a real platform adapter is installed. This file is not a claim of playable online multiplayer. Existing game files and LAN behavior are not modified by this change.

# Async online bootstrap

The `online.lua` facade now targets `online_room_async.lua`, not the legacy
blocking room implementation. Room creation, joining, and ready changes are
callback-based; the game must call `Online.update(dt)` every frame while the
online screens or match are active.

## Runtime composition

`online_bootstrap.lua` composes the Android asynchronous HTTPS driver and the
native WebRTC Lua module. Call:

```lua
local Bootstrap = require("online_bootstrap")
local ok, err = Bootstrap.configure("https://YOUR-WORKER-URL.workers.dev")
```

The URL is a placeholder. Replace it with the deployed Worker origin. The
bootstrap fails closed if the URL, HTTPS bridge, or WebRTC module is missing.
It uses the STUN-only configuration and does not add TURN or a gameplay relay.

After configuration, use `Bootstrap.online()` to obtain the async facade.
Callbacks for create/join/ready report `(success, error)`; do not treat their
return value as completed room creation.

## Current limits

This is a composition layer, not a playable game integration. It does not
unlock the Multiplayer menu card or alter `menu.lua`, `main.lua`, or
`network.lua`. The native Android HTTPS and WebRTC modules still need to be
compiled and tested against the exact LÖVE 11.5 Android source tree. The
original game's online menu and host-authoritative snapshot/input loop are
still separate integration work. LAN must remain unchanged.

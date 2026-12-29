# Original game integration contract

This document defines the exact boundary for connecting the original LÖVE game
to `online_game_binding.lua`. The original archive's `menu.lua` and
`main.lua` are not currently tracked in this repository, so this contract
must be applied to the source archive rather than silently replacing or
recreating those files.

## Required separation

- Keep `network.lua` byte-for-byte unchanged.
- Keep all existing LAN route names and `config.mode == "lan"` /
  `config.mode == "client"` branches unchanged.
- Add distinct `online` (host simulation) and `online_client` (snapshot
  renderer) mode values.
- Never send online packets through `Net` or the LAN UDP transport.

## Session startup

After the host has all players ready and the direct DataChannels are open,
call `Online.startMatch()`. The client enters gameplay only after receiving
the host's `match_start` packet (the room orchestrator changes its state to
`playing`). Then construct:

```lua
local Binding = require("online_game_binding")
local binding = Binding.new(Online, {
    readLocalInput = function()
        local c = controls[1]
        return { dx = c.dx, dy = c.dy, skill = skillPressed,
                 actions = pendingActions }
    end,
    captureFrame = function()
        return makeFrame()
    end,
    applyRemoteInput = function(input)
        -- Apply validated input to the authoritative player indexed by
        -- input.playerId. Do not simulate remote clients on their devices.
    end,
    applyFrame = function(authoritativeFrame)
        -- Client renderer replaces/interpolates its render frame from this.
    end
})
```

Call `Online.update(dt)` and `binding:update(dt)` every frame while online
gameplay is active. On host, the game's normal fixed-step simulation remains
authoritative; `applyRemoteInput` only updates input state consumed by that
simulation. On clients, do not call the local physics simulation; render the
latest host frame.

## Mapping and packet rules

Room player IDs are `p1` through `p4`; game player slots are numeric 1
through 4. The binding maps these IDs and uses the six-character room code as
the match identifier. Input is clamped and sequence-checked by
`online_protocol.lua`; only the host creates snapshots. Do not trust a
client-provided position, health, weapon state, winner, or physics state.

The input callback should map the authenticated sender's player slot to its
existing game character. It must reject any slot that is not currently in the
room roster. A client receives snapshots only from the host.

## Why the Multiplayer card remains locked

A menu route is not sufficient to claim multiplayer works. The following
gates remain mandatory before unlocking it in a release build:

1. Configure a real deployed HTTPS Worker URL.
2. Compile and package `native_http_c` and `webrtc_native` against the
   pinned LÖVE 11.5 Android source/dependency versions.
3. Validate direct STUN-only DataChannels on two devices on separate networks.
4. Apply the callbacks above to the exact original game source, then verify
   host authority, client rendering, disconnect handling, and LAN regression.
5. Produce and test the final `.love` and Android package.

No relay or TURN fallback is permitted. Some carrier NAT/CGNAT combinations
will not establish direct P2P and must report a clear connection error.

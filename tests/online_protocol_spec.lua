-- tests/online_protocol_spec.lua
-- Run with: lua tests/online_protocol_spec.lua
local Protocol = require("online_protocol")

local host = Protocol.newSession("match-test-1", 1, "host")
local client = Protocol.newSession("match-test-1", 2, "client")

local input = Protocol.makeInput(client, 0.5, -1, true, { "throw", "unknown" })
local accepted = assert(Protocol.acceptInput(host, input, 2))
assert(accepted.playerId == 2)
assert(accepted.dx == 0.5 and accepted.dy == -1 and accepted.skill == true)
assert(#accepted.actions == 1 and accepted.actions[1] == "throw")

local stale, staleErr = Protocol.acceptInput(host, input, 2)
assert(stale == nil and staleErr == "stale_input")

local bad = Protocol.makeInput(client, 0, 0, false, {})
bad.dx = 5
local invalid, invalidErr = Protocol.acceptInput(host, bad, 2)
assert(invalid == nil and invalidErr == "invalid_input_payload")

local snapshot = Protocol.makeSnapshot(host, {
    players = { { 1, 2, 3 } },
    shots = {}, rings = {}, strikes = {}, fx = {},
}, 10)
local frame, tick = Protocol.acceptSnapshot(client, snapshot, 1)
assert(frame and tick == 10 and #frame.players == 1)

local replay, replayErr = Protocol.acceptSnapshot(client, snapshot, 1)
assert(replay == nil and replayErr == "stale_snapshot")

local spoof, spoofErr = Protocol.acceptInput(host, input, 3)
assert(spoof == nil and spoofErr == "sender_mismatch")

print("online_protocol_spec: all tests passed")

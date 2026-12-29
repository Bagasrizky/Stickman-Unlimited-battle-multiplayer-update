-- Run with: luajit tests/test_serverless_p2p.lua
package.path = "./?.lua;../?.lua;" .. package.path

local Json = require("online_json")
local sample = {
    protocol = "stickman-p2p-manual", version = 1, from = "p1", to = "p2",
    signals = {
        { kind = "offer", payload = { sdp = "v=0\\r\\n", type = "offer" } },
        { kind = "ice", payload = { candidate = "candidate:1", mid = "0" } },
    },
}
local encoded = Json.encode(sample)
local decoded, decodeErr = Json.decode(encoded)
assert(decoded and decoded.signals[1].payload.sdp == "v=0\\r\\n", tostring(decodeErr))

local function mockPeer()
    local peer = {}
    function peer.setSignalHandler(fn) peer.handler = fn; return true end
    function peer.onSignal(id, kind, payload)
        peer.last = { id = id, kind = kind, payload = payload }
        return true
    end
    return peer
end

local Manual = require("online_manual_signaling")
local hostPeer, clientPeer = mockPeer(), mockPeer()
local host, client = Manual.new(hostPeer, "p1"), Manual.new(clientPeer, "p2")
hostPeer.handler("p2", "offer", { sdp = "offer-sdp", type = "offer" })
hostPeer.handler("p2", "ice", { candidate = "candidate:1", mid = "0" })
local invitation = assert(host:exportFor("p2"))
local imported, count = client:importFrom(invitation, "p1")
assert(imported and count == 2)
assert(clientPeer.last.kind == "ice")
clientPeer.handler("p1", "answer", { sdp = "answer-sdp", type = "answer" })
local answer = assert(client:exportFor("p1"))
local accepted, answerCount = host:importFrom(answer, "p2")
assert(accepted and answerCount == 1)
assert(hostPeer.last.kind == "answer")
assert(not host:importFrom(answer, "p3"))
local invalidEnvelope = Json.encode({
    protocol = "stickman-p2p-manual", version = 1, from = "p2", to = "p1",
    signals = { { kind = "offer", payload = { sdp = string.rep("x", 196609) } } },
})
local invalid, invalidErr = host:importFrom(invalidEnvelope, "p2")
assert(not invalid and invalidErr == "invalid_signal_entry")
local badSignal = hostPeer.handler("p1", "offer", { sdp = "unexpected-self-signal" })
assert(badSignal == false)

local nativePeers = {}
package.preload.webrtc_native = function()
    return {
        available = function() return true end,
        setSignalHandler = function() return true end,
        createPeer = function(id, initiator)
            nativePeers[id] = { open = false, initiator = initiator }
            return true
        end,
        onSignal = function(id) assert(nativePeers[id]); return true end,
        pollEvents = function() return {} end,
        sendData = function(id, data)
            assert(nativePeers[id] and nativePeers[id].open)
            nativePeers[id].lastData = data
            return true
        end,
        isOpen = function(id) return nativePeers[id] and nativePeers[id].open or false end,
        closePeer = function(id) nativePeers[id] = nil; return true end,
        closeAll = function() nativePeers = {} end,
    }
end

local P2P = require("online_p2p_bootstrap")
assert(P2P.configure("p1", {}))
assert(P2P.syncPeers({
    { id = "p1", host = true }, { id = "p2" }, { id = "p3" }, { id = "p4" },
}, "p1", "host"))
assert(nativePeers.p2 and nativePeers.p3 and nativePeers.p4)
local tooMany, tooManyErr = P2P.syncPeers({
    { id = "p1", host = true }, { id = "p2" }, { id = "p3" },
    { id = "p4" }, { id = "p5" },
}, "p1", "host")
assert(not tooMany and tooManyErr == "invalid_peer_roster")
local duplicate, duplicateErr = P2P.syncPeers({
    { id = "p1", host = true }, { id = "p2" }, { id = "p2" },
}, "p1", "host")
assert(not duplicate and duplicateErr == "invalid_peer_roster")
nativePeers.p2.open = true
assert(P2P.send({ protocol = "lobby-test", type = "ping" }, "p2"))
assert(nativePeers.p2.lastData)
local sent, sendErr = P2P.send({ protocol = "lobby-test", type = "ping" }, "p3")
assert(not sent and sendErr == "datachannel_not_open")
P2P.close()
assert(next(nativePeers) == nil)

print("serverless manual signaling and P2P lobby transport tests passed")

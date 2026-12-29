-- End-to-end native WebRTC loopback smoke test (two peer connections, no STUN/TURN).
-- This validates SDP/ICE routing, DataChannel open, payload delivery and cleanup.
local native = require("webrtc_native")
assert(native.available() == true)

local routedSignals = 0
native.setSignalHandler(function(from, kind, payload)
    local target = from == "peer-a" and "peer-b" or "peer-a"
    local ok, err = native.onSignal(target, kind, payload)
    assert(ok == true, "signal route failed: " .. tostring(err))
    routedSignals = routedSignals + 1
end)

assert(native.createPeer("peer-a", true, {}) == true)
assert(native.createPeer("peer-b", false, {}) == true)

local deadline = os.time() + 20
local sent, received = false, false
while os.time() <= deadline do
    local events = native.pollEvents()
    for _, event in ipairs(events) do
        if event.type == "data" and event.peerId == "peer-b" and event.data == "stickman-webrtc-loopback-v1" then
            received = true
        end
    end

    if native.isOpen("peer-a") and native.isOpen("peer-b") and not sent then
        assert(native.sendData("peer-a", "stickman-webrtc-loopback-v1") == true)
        sent = true
    end
    if received then break end
    os.execute("sleep 0.02")
end

assert(routedSignals >= 2, "expected offer and answer signaling")
assert(sent, "DataChannel did not open on both peers")
assert(received, "DataChannel payload was not delivered")
assert(native.closePeer("peer-a") == true)
assert(native.closePeer("peer-b") == true)
assert(native.closeAll() == nil)
print("native WebRTC loopback passed: SDP/ICE, DataChannel, payload, cleanup")

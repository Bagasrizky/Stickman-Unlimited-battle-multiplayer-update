package.path = "./?.lua;../?.lua;" .. package.path
local Adapter = require("online_webrtc")
local Json = require("online_json")

local function fakeNative()
    local n = { peers = {}, events = {}, sent = {}, closed = {}, signal = nil }
    function n.available() return true end
    function n.setSignalHandler(fn) n.signal = fn; return true end
    function n.createPeer(id, initiator, ice)
        n.peers[id] = { initiator=initiator, ice=ice, open=false }
        return true
    end
    function n.onSignal(id, kind, payload) n.lastSignal={id=id,kind=kind,payload=payload}; return true end
    function n.pollEvents() local e=n.events; n.events={}; return e end
    function n.sendData(id, data) n.sent[#n.sent+1]={id=id,data=data}; return true end
    function n.isOpen(id) return n.peers[id] and n.peers[id].open or false end
    function n.closePeer(id) n.closed[#n.closed+1]=id; n.peers[id]=nil end
    function n.closeAll() n.allClosed=true; n.peers={} end
    return n
end

local native = fakeNative()
local transport = Adapter.new(native, {"stun:stun.example:3478"})
assert(transport.available())
local sentSignal
transport.setSignalHandler(function(id, kind, payload)
    sentSignal={id=id,kind=kind,payload=payload}; return true
end)
assert(transport.syncPeers({
    {id="p1",host=true},{id="p2"},{id="p3"},{id="p4"}
}, "p1", "host"))
assert(native.peers.p2.initiator and native.peers.p3.initiator and native.peers.p4.initiator)
assert(transport.startDataChannels({}, "p1") == false)
native.peers.p2.open=true; native.peers.p3.open=true; native.peers.p4.open=true
assert(transport.startDataChannels({}, "p1") == true)
assert(transport.sendData({kind="snapshot",seq=9}))
assert(#native.sent == 3)
assert(Json.decode(native.sent[1].data).seq == 9)

native.events={{type="data",peerId="p2",data='{"kind":"input","seq":3}'}}
transport.update(0.016)
local events=transport.consumeEvents()
assert(#events == 1 and events[1].type == "gameplay" and events[1].packet.seq == 3)

native.signal("p2","ice",{candidate="candidate:1",mid="0"})
assert(sentSignal and sentSignal.id=="p2" and sentSignal.kind=="ice")
assert(transport.onSignal("p2","answer",{sdp="v=0"}))
assert(native.lastSignal.id=="p2")

transport.closeAll()
assert(native.allClosed and transport.available())
assert(transport.syncPeers({{id="p1",host=true},{id="p2"}}, "p1", "host"))
native.signal("p2", "ice", {candidate="candidate:2"})
assert(sentSignal and sentSignal.payload.candidate == "candidate:2")

local clientNative=fakeNative()
local client=Adapter.new(clientNative, {})
assert(client.syncPeers({{id="p1",host=true},{id="p2"},{id="p3"}}, "p3", "client"))
assert(clientNative.peers.p1 and not clientNative.peers.p2)
assert(clientNative.peers.p1.initiator == false)
print("online_webrtc_spec: ok")

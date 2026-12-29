package.path = "./?.lua;../?.lua;" .. package.path
local Session = require("online_game_session")
local Protocol = require("online_protocol")

local function fakeRoom()
    local room={events={},sent={}}
    function room:consumeGameplayEvents() local e=self.events;self.events={};return e end
    function room:sendGameplay(packet) self.sent[#self.sent+1]=packet;return true end
    return room
end

local hostRoom=fakeRoom()
local host=Session.new(hostRoom,"ABC123",1,"host",{{id="p1",host=true},{id="p2"}})
local clientProtocol=Protocol.newSession("ABC123",2,"client")
hostRoom.events={{type="gameplay",peerId="p2",packet=Protocol.makeInput(clientProtocol,0.5,-0.5,true,{"throw"})}}
local applied
assert(host:update(0.05,nil,function() return {players={{x=1,y=2}}} end,function(input) applied=input end))
assert(applied and applied.playerId==2 and applied.dx==0.5)
assert(#hostRoom.sent==1 and hostRoom.sent[1].type=="snapshot")

local clientRoom=fakeRoom()
local client=Session.new(clientRoom,"ABC123",2,"client",{{id="p1",host=true},{id="p2"}})
local hostProtocol=Protocol.newSession("ABC123",1,"host")
local snapshot=Protocol.makeSnapshot(hostProtocol,{players={{x=10,y=20}}},1)
clientRoom.events={{type="gameplay",peerId="p1",packet=snapshot}}
local appliedFrame,appliedTick
assert(client:update(1/30,{dx=1,dy=0,skill=false,actions={"throw"}},nil,nil,function(frame,tick)
    appliedFrame,appliedTick=frame,tick
end))
assert(appliedFrame and appliedTick==1)
assert(#clientRoom.sent==1 and clientRoom.sent[1].type=="input")

local spoofRoom=fakeRoom()
local spoof=Session.new(spoofRoom,"ABC123",1,"host",{{id="p1",host=true},{id="p2"}})
local bad=Protocol.makeInput(clientProtocol,0,0,false,{})
bad.sender=3
spoofRoom.events={{type="gameplay",peerId="p2",packet=bad}}
spoof:update(0,nil,nil)
assert(spoof.lastError=="sender_mismatch")
print("online_game_session_spec: ok")

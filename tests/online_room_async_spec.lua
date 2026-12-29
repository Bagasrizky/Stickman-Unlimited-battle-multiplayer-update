local Room = require("online_room_async")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fixture()
    local driver = { pending = {}, events = {}, nextId = 0 }
    function driver.start(id, method, url, body)
        driver.pending[id] = {method=method, url=url, body=body}
        return true
    end
    function driver.poll()
        local events = driver.events
        driver.events = {}
        return events
    end
    function driver.cancel() return true end
    function driver.close() driver.closed = true end
    local peer = { signals={}, synced=0, closed=0, pendingEvents={} }
    function peer.available() return true end
    function peer.setSignalHandler(fn) peer.signalHandler = fn end
    function peer.onSignal(from, kind, payload)
        peer.signals[#peer.signals+1] = {from=from, kind=kind, payload=payload}
        return true
    end
    function peer.syncPeers() peer.synced = peer.synced + 1; return true end
    function peer.startDataChannels() return true end
    function peer.sendData(packet) peer.lastPacket = packet; return true end
    function peer.update() end
    function peer.consumeEvents() local e=peer.pendingEvents; peer.pendingEvents={}; return e end
    function peer.closeAll() peer.closed = peer.closed + 1 end
    local room = Room.new("https://signal.example", driver, peer)
    local function complete(id, status, payload, err)
        driver.events = {{id=id, status=status or 200, payload=payload, error=err}}
        room:update(0)
    end
    return room, driver, peer, complete
end

test("create stays connecting until async create and state complete", function()
    local room, driver, _, complete = fixture()
    local called
    local createId = assert(room:create(function(ok) called = ok end))
    assert(room.status == "connecting" and called == nil)
    complete(createId, 201, {code="ABC123", playerId="host", token="secret"})
    assert(room.status == "connecting")
    local stateId
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then stateId=id end end
    assert(stateId)
    complete(stateId, 200, {players={{id="host",ready=true}}, allReady=true})
    assert(room.status == "lobby" and called == true and room.role == "host")
end)

test("join rejects unavailable peer and otherwise creates client lobby", function()
    local room, driver, peer, complete = fixture()
    local called
    local joinId = assert(room:join("abc123", function(ok) called = ok end))
    complete(joinId, 200, {playerId="guest", token="guest-token"})
    local stateId
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then stateId=id end end
    complete(stateId, 200, {players={{id="host"},{id="guest"}}, allReady=false})
    assert(called == true and room.status == "lobby" and room.role == "client")
    peer.available = function() return false end
    local failed = Room.new("https://signal.example", driver, peer)
    local id, err = failed:join("ABC123", function() end)
    assert(id == nil and err == "WebRTC native bridge belum tersedia")
end)

test("ready state and start gate are asynchronous and host-authoritative", function()
    local room, driver, peer, complete = fixture()
    local createId = assert(room:create(function() end))
    complete(createId, 201, {code="ABC123", playerId="host", token="secret"})
    local stateId
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then stateId=id end end
    complete(stateId, 200, {players={{id="host",ready=true}}, allReady=false})
    assert(not room:canStart())
    local readyId = assert(room:setReady(true, function(ok) assert(ok) end))
    complete(readyId, 200, {players={{id="host",ready=true},{id="guest",ready=true}}, allReady=true})
    assert(room:canStart())
    assert(room:startMatch() and room.status == "playing")
    assert(peer.lastPacket.type == "match_start" and peer.lastPacket.version == 1)
    assert(room:sendGameplay({seq=1}))
end)




test("syncs peer roster before applying incoming WebRTC offer", function()
    local room, driver, peer, complete = fixture()
    local joinId = assert(room:join("ABC123", function() end))
    complete(joinId, 200, {playerId="p2", token="guest-token"})
    local initialState
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then initialState=id end end
    complete(initialState, 200, {players={{id="p1",host=true},{id="p2"}}, allReady=false})
    peer.onSignal = function(from, kind, payload)
        assert(peer.synced > 0, "peer must exist before incoming offer is applied")
        peer.signals[#peer.signals+1] = {from=from,kind=kind,payload=payload}
        return true
    end
    for _ = 1, 4 do room:update(0.1) end
    local statePoll
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then statePoll=id end end
    assert(statePoll)
    complete(statePoll, 200, {players={{id="p1",host=true},{id="p2"}},allReady=false})
    local signalPoll
    for id, req in pairs(driver.pending) do if req.url:match("/poll$") then signalPoll=id end end
    assert(signalPoll)
    complete(signalPoll, 200, {messages={{from="p1",type="offer",payload={sdp="v=0"}}}})
    assert(#peer.signals == 1 and peer.signals[1].kind == "offer")
end)

test("client enters playing only after host match-start DataChannel packet", function()
    local room, driver, peer, complete = fixture()
    local joinId = assert(room:join("ABC123", function() end))
    complete(joinId, 200, {playerId="guest", token="guest-token"})
    local stateId
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then stateId=id end end
    complete(stateId, 200, {players={{id="p1",host=true,ready=true},{id="guest",ready=true}}, allReady=true})
    assert(room.role == "client" and room.hostId == "p1" and room.status == "lobby")
    peer.pendingEvents={{type="gameplay",peerId="p1",packet={version=1,type="match_start",roomCode="ABC123"}}}
    room:update(0)
    assert(room.status == "playing")
    local received=room:consumeGameplayEvents()
    assert(#received == 1 and received[1].packet.type == "match_start")
end)

test("DataChannel not ready keeps lobby available for retry", function()
    local room, driver, peer, complete = fixture()
    local createId = assert(room:create(function() end))
    complete(createId, 201, {code="ABC123", playerId="host", token="secret"})
    local stateId
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then stateId=id end end
    complete(stateId, 200, {players={{id="host",ready=true},{id="guest",ready=true}}, allReady=true})
    local attempts = 0
    peer.startDataChannels = function()
        attempts = attempts + 1
        if attempts == 1 then return false, "datachannel_not_ready" end
        return true
    end
    local started, err = room:startMatch()
    assert(started == nil and err == "datachannel_not_ready")
    assert(room.status == "lobby")
    assert(room:startMatch() == true and room.status == "playing")
end)

test("leave closes peers and clears local room state", function()
    local room, driver, peer, complete = fixture()
    local createId = assert(room:create(function() end))
    complete(createId, 201, {code="ABC123", playerId="host", token="secret"})
    local stateId
    for id, req in pairs(driver.pending) do if req.url:match("/rooms/ABC123$") then stateId=id end end
    complete(stateId, 200, {players={{id="host"}}, allReady=false})
    local leaveId = assert(room:leave(function(ok) assert(ok) end))
    assert(peer.closed > 0)
    complete(leaveId, 200, {ok=true})
    assert(room.status == "offline" and room.roomCode == nil)
end)

io.write("All async room tests passed.\n")

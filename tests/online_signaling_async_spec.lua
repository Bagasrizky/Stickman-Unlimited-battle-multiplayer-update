local Signaling = require("online_signaling_async")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fixture()
    local driver = { pending = {}, cancelled = {} }
    function driver.start(id, method, url, body)
        driver.pending[id] = { method=method, url=url, body=body }
        return true
    end
    function driver.poll()
        local out = driver.events or {}
        driver.events = {}
        return out
    end
    function driver.cancel(id) driver.cancelled[#driver.cancelled+1] = id; return true end
    function driver.close() driver.closed = true end
    local client = Signaling.new("https://signal.example/", driver)
    local function respond(id, status, payload, err)
        driver.events = {{id=id, status=status or 200, payload=payload, error=err}}
        client:update(0)
    end
    return client, driver, respond
end

test("requires HTTPS base URL and callbacks", function()
    assert(not pcall(Signaling.new, "http://signal.example", {}))
    local client = fixture()
    local id, err = client:createRoom()
    assert(id == nil and err == "callback_required")
    id, err = client:joinRoom("ABC123")
    assert(id == nil and err == "callback_required")
end)

test("creates room asynchronously and stores host credentials", function()
    local client, driver, respond = fixture()
    local got, failure
    local id = assert(client:createRoom(function(result, err) got, failure = result, err end))
    assert(got == nil and driver.pending[id].url == "https://signal.example/rooms")
    respond(id, 200, {code="ABC123", playerId="host", token="secret"})
    assert(got.code == "ABC123" and failure == nil)
    assert(client:isInRoom() and client.role == "host")
end)

test("validates room code and join response", function()
    local client, driver, respond = fixture()
    local id, err = client:joinRoom("bad", function() end)
    assert(id == nil and err == "invalid_room_code")
    id = assert(client:joinRoom("abc123", function(result, failure)
        assert(result == nil and failure == "invalid_join_response")
    end))
    assert(driver.pending[id].url:match("/rooms/ABC123/join$"))
    respond(id, 200, {playerId="guest"})
end)

test("authenticated ready and signal requests remain HTTPS", function()
    local client, driver, respond = fixture()
    local createId = assert(client:createRoom(function() end))
    respond(createId, 200, {code="ABC123", playerId="host", token="secret"})
    local readyId = assert(client:setReady(true, function(result) assert(result.ok) end))
    assert(driver.pending[readyId].body.token == "secret")
    respond(readyId, 200, {ok=true})
    local signalId = assert(client:sendSignal("peer", "offer", {sdp="offer"}, function(result)
        assert(result.ok)
    end))
    assert(driver.pending[signalId].body.type == "offer")
    respond(signalId, 200, {ok=true})
end)

test("poll validates message collection", function()
    local client, _, respond = fixture()
    local createId = assert(client:createRoom(function() end))
    respond(createId, 200, {code="ABC123", playerId="host", token="secret"})
    local id = assert(client:pollSignals(function(messages, err)
        assert(messages == nil and err == "invalid_signal_queue")
    end))
    respond(id, 200, {messages="invalid"})
end)

test("HTTP errors reach callback and leave clears local credentials", function()
    local client, _, respond = fixture()
    local createId = assert(client:createRoom(function() end))
    respond(createId, 200, {code="ABC123", playerId="host", token="secret"})
    local failedId = assert(client:getState(function(result, err) assert(result == nil and err == "room_closed") end))
    respond(failedId, 404, {error="room_closed"})
    local leaveId = assert(client:leave(function(ok) assert(ok) end))
    respond(leaveId, 200, {ok=true})
    assert(not client:isInRoom())
end)

test("close cancels pending queue and rejects future operations", function()
    local client, driver = fixture()
    assert(client:createRoom(function() end))
    client:close()
    assert(driver.closed == true)
    local id, err = client:createRoom(function() end)
    assert(id == nil and err == "transport_closed")
end)

io.write("All async signaling tests passed.\n")

local Signaling = require("online_signaling")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fakeTransport(handler)
    local calls = {}
    return {
        calls = calls,
        request = function(method, url, body)
            calls[#calls + 1] = { method = method, url = url, body = body }
            return handler(method, url, body, #calls)
        end
    }
end

test("requires HTTPS and an HTTP transport", function()
    assert(not pcall(Signaling.new, "http://example.test", { request = function() end }))
    assert(not pcall(Signaling.new, "https://example.test", {}))
end)

test("creates a room and stores host credentials", function()
    local transport = fakeTransport(function()
        return 201, { code = "AB23CD", playerId = "p1", token = "secret", maxPlayers = 4 }
    end)
    local client = Signaling.new("https://signal.example/", transport)
    local result = assert(client:createRoom())
    assert(result.code == "AB23CD" and result.playerId == "p1")
    assert(client:isInRoom() and client.role == "host")
    assert(transport.calls[1].url == "https://signal.example/rooms")
end)

test("joins with normalized room code", function()
    local transport = fakeTransport(function()
        return 201, { playerId = "p2", token = "guest-token" }
    end)
    local client = Signaling.new("https://signal.example", transport)
    local result = assert(client:joinRoom("ab23cd"))
    assert(result.playerId == "p2")
    assert(transport.calls[1].url == "https://signal.example/rooms/AB23CD/join")
    assert(client.role == "client")
end)

test("ready and signaling requests carry the room token", function()
    local transport = fakeTransport(function(method, url)
        if url:match("/join$") then
            return 201, { playerId = "p2", token = "guest-token" }
        end
        if url:match("/ready$") then return 200, { allReady = true, players = {} } end
        if url:match("/signal$") then return 200, { accepted = true } end
        return 500, { error = "unexpected" }
    end)
    local client = Signaling.new("https://signal.example", transport)
    assert(client:joinRoom("AB23CD"))
    assert(client:setReady(true))
    assert(client:sendSignal("p1", "offer", { sdp = "offer-data" }))
    assert(transport.calls[2].body.token == "guest-token")
    assert(transport.calls[2].body.ready == true)
    assert(transport.calls[3].body.token == "guest-token")
    assert(transport.calls[3].body.to == "p1")
    assert(transport.calls[3].body.type == "offer")
end)

test("poll returns only the messages array", function()
    local transport = fakeTransport(function(method, url)
        if url:match("/join$") then return 201, { playerId = "p2", token = "guest-token" } end
        if url:match("/poll$") then
            return 200, { messages = { { from = "p1", type = "ice", payload = { candidate = "x" } } } }
        end
        return 500, { error = "unexpected" }
    end)
    local client = Signaling.new("https://signal.example", transport)
    assert(client:joinRoom("AB23CD"))
    local messages = assert(client:pollSignals())
    assert(#messages == 1 and messages[1].from == "p1")
end)

test("leave clears local credentials even when the request fails", function()
    local transport = fakeTransport(function(method, url)
        if url:match("/join$") then return 201, { playerId = "p2", token = "guest-token" } end
        return 503, { error = "temporarily_unavailable" }
    end)
    local client = Signaling.new("https://signal.example", transport)
    assert(client:joinRoom("AB23CD"))
    local ok, err = client:leave()
    assert(ok == nil and err == "temporarily_unavailable")
    assert(not client:isInRoom() and client.token == nil and client.roomCode == nil)
end)

test("rejects invalid targets, signal types, and room codes", function()
    local transport = fakeTransport(function()
        return 201, { playerId = "p2", token = "guest-token" }
    end)
    local client = Signaling.new("https://signal.example", transport)
    assert(client:joinRoom("AB23CD"))
    assert(select(2, client:sendSignal("p2", "offer", {})) == "invalid_target")
    assert(select(2, client:sendSignal("p1", "gameplay", {})) == "invalid_signal_type")
    local fresh = Signaling.new("https://signal.example", transport)
    assert(select(2, fresh:joinRoom("bad")) == "invalid_room_code")
end)

io.write("All online signaling tests passed.\n")

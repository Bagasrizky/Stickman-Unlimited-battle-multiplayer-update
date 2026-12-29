local Online = require("online")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fakeHttp()
    local calls = {}
    return {
        calls = calls,
        request = function(method, url, body)
            calls[#calls + 1] = { method = method, url = url, body = body }
            if url:match("/rooms$") then
                return 201, { code = "AB23CD", playerId = "p1", token = "host-token" }
            end
            if url:match("/rooms/AB23CD$") then
                return 200, { players = { {id="p1", ready=true} }, allReady=false }
            end
            return 500, { error = "unexpected_request" }
        end
    }
end

local function fakePeer()
    return {
        available = function() return true end,
        setSignalHandler = function() end,
        closeAll = function() end,
    }
end

test("exposes a safe offline state before configuration", function()
    local state = Online.state()
    assert(state.status == "offline")
    assert(not Online.available())
end)

test("configures the shared room lifecycle and creates a host room", function()
    local http = fakeHttp()
    local peer = fakePeer()
    assert(Online.configure("https://signal.example", http, peer))
    assert(Online.available())
    assert(Online.createRoom())
    local state = Online.state()
    assert(state.status == "lobby" and state.role == "host")
    assert(state.roomCode == "AB23CD" and state.playerId == "p1")
    assert(#http.calls == 2)
    Online.leave()
    assert(Online.state().status == "offline")
end)

test("rejects non-HTTPS configuration", function()
    local ok, err = Online.configure("http://signal.example", fakeHttp(), fakePeer())
    assert(ok == nil and err == "baseUrl wajib HTTPS")
end)

io.write("All online facade tests passed.\n")

local Room = require("online_room")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function makeTransport(responses)
    local calls = {}
    return {
        calls = calls,
        request = function(method, url, body)
            calls[#calls + 1] = { method = method, url = url, body = body }
            local response = table.remove(responses, 1)
            assert(response, "unexpected HTTP request: " .. method .. " " .. url)
            return response[1], response[2]
        end
    }
end

local function makePeer()
    local peer = {
        signalHandler = nil, closed = 0, syncCount = 0, channelStarts = 0,
        received = {}, sent = {}
    }
    function peer.available() return true end
    function peer.setSignalHandler(handler) peer.signalHandler = handler end
    function peer.closeAll() peer.closed = peer.closed + 1 end
    function peer.onSignal(from, kind, payload)
        peer.received[#peer.received + 1] = { from = from, kind = kind, payload = payload }
        return true
    end
    function peer.syncPeers(players, localId, role)
        peer.syncCount = peer.syncCount + 1
        peer.syncedPlayers, peer.localId, peer.role = players, localId, role
        return true
    end
    function peer.startDataChannels(players, localId)
        peer.channelStarts = peer.channelStarts + 1
        peer.channelPlayers, peer.channelLocalId = players, localId
        return true
    end
    function peer.sendData(packet)
        peer.sent[#peer.sent + 1] = packet
        return true
    end
    return peer
end

test("creates host room and requires all peers ready before starting", function()
    local http = makeTransport({
        {201, { code = "AB23CD", playerId = "p1", token = "host-token" }},
        {200, { players = { {id="p1", ready=true}, {id="p2", ready=true} }, allReady=true }}
    })
    local peer = makePeer()
    local room = Room.new("https://signal.example", http, peer)
    assert(room:create())
    assert(room.status == "lobby" and room.role == "host")
    assert(room.roomCode == "AB23CD" and room.playerId == "p1")
    assert(room:canStart())
    assert(room:startMatch())
    assert(room.status == "playing" and peer.channelStarts == 1)
end)

test("client cannot start a match and can send gameplay only after start", function()
    local http = makeTransport({
        {201, { playerId = "p2", token = "guest-token" }},
        {200, { players = { {id="p1", ready=true}, {id="p2", ready=false} }, allReady=false }}
    })
    local peer = makePeer()
    local room = Room.new("https://signal.example", http, peer)
    assert(room:join("ab23cd"))
    assert(room.role == "client" and room.roomCode == "AB23CD")
    assert(not room:canStart())
    local ok, err = room:sendGameplay({ type = "input" })
    assert(ok == nil and err == "match_not_started")
end)

test("polls state and delivers incoming SDP/ICE to native peer adapter", function()
    local http = makeTransport({
        {201, { code = "AB23CD", playerId = "p1", token = "host-token" }},
        {200, { players = { {id="p1", ready=true}, {id="p2", ready=true} }, allReady=true }},
        {200, { players = { {id="p1", ready=true}, {id="p2", ready=true} }, allReady=true }},
        {200, { messages = { {from="p2", type="offer", payload={sdp="offer"}} } }}
    })
    local peer = makePeer()
    local room = Room.new("https://signal.example", http, peer)
    assert(room:create())
    for _ = 1, 4 do room:update(0.1) end
    assert(#peer.received == 1)
    assert(peer.received[1].from == "p2" and peer.received[1].kind == "offer")
    assert(peer.syncCount == 1)
end)

test("native-generated signaling is posted through HTTPS signaling only", function()
    local http = makeTransport({
        {201, { code = "AB23CD", playerId = "p1", token = "host-token" }},
        {200, { players = { {id="p1", ready=true}, {id="p2", ready=true} }, allReady=true }},
        {200, { accepted = true }}
    })
    local peer = makePeer()
    local room = Room.new("https://signal.example", http, peer)
    assert(room:create())
    assert(peer.signalHandler("p2", "answer", {sdp="answer"}))
    local call = http.calls[3]
    assert(call.url == "https://signal.example/rooms/AB23CD/signal")
    assert(call.body.to == "p2" and call.body.type == "answer")
end)

test("host leave closes peer connections and clears local room state", function()
    local http = makeTransport({
        {201, { code = "AB23CD", playerId = "p1", token = "host-token" }},
        {200, { players = { {id="p1", ready=true} }, allReady=false }},
        {200, { closed = true }}
    })
    local peer = makePeer()
    local room = Room.new("https://signal.example", http, peer)
    assert(room:create())
    assert(room:leave())
    assert(peer.closed >= 1)
    assert(room.status == "offline" and room.roomCode == nil)
end)

io.write("All online room tests passed.\n")

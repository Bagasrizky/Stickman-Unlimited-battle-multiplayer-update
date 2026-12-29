-- online.lua : facade terpisah untuk transport online.
-- Tidak mengubah network.lua (LAN). Implementasi native WebRTC harus menyediakan
-- adapter melalui Online.attach(adapter) sebelum fitur online dapat digunakan.
local Online = {}

local adapter
local state = {
    status = "offline", -- offline / connecting / lobby / playing / error
    role = nil,          -- host / client
    roomCode = nil,
    playerId = nil,
    players = {},
    ready = {},
    error = nil,
}

local function fail(message)
    state.status = "error"
    state.error = message
    return false, message
end

local function reset()
    state.status = "offline"
    state.role = nil
    state.roomCode = nil
    state.playerId = nil
    state.players = {}
    state.ready = {}
    state.error = nil
end

local function hasMethod(name)
    return adapter and type(adapter[name]) == "function"
end

-- Adapter berasal dari native bridge Android/desktop, bukan dari network.lua.
function Online.attach(value)
    if value ~= nil and type(value) ~= "table" then
        return false, "Adapter online harus berupa table"
    end
    adapter = value
    return true
end

function Online.available()
    return hasMethod("available") and adapter.available() == true
end

function Online.state()
    return state
end

function Online.createRoom()
    if not Online.available() then
        return fail("WebRTC native bridge belum terpasang pada build ini")
    end
    if not hasMethod("createRoom") then return fail("Adapter tidak menyediakan createRoom") end
    state.status, state.error = "connecting", nil
    local ok, result = pcall(adapter.createRoom)
    if not ok or type(result) ~= "table" then
        return fail(ok and "Respons createRoom tidak valid" or tostring(result))
    end
    state.role = "host"
    state.roomCode = result.roomCode
    state.playerId = result.playerId
    state.players = result.players or {}
    state.status = "lobby"
    return true, state
end

function Online.joinRoom(code)
    if type(code) ~= "string" or not code:match("^[A-Za-z0-9%-]+$") or #code < 4 or #code > 12 then
        return fail("Kode room tidak valid")
    end
    if not Online.available() then
        return fail("WebRTC native bridge belum terpasang pada build ini")
    end
    if not hasMethod("joinRoom") then return fail("Adapter tidak menyediakan joinRoom") end
    state.status, state.error = "connecting", nil
    local ok, result = pcall(adapter.joinRoom, code)
    if not ok or type(result) ~= "table" then
        return fail(ok and "Respons joinRoom tidak valid" or tostring(result))
    end
    state.role = "client"
    state.roomCode = result.roomCode or code
    state.playerId = result.playerId
    state.players = result.players or {}
    state.status = "lobby"
    return true, state
end

function Online.setReady(value)
    if state.status ~= "lobby" then return fail("Pemain tidak sedang berada di lobby") end
    if not hasMethod("setReady") then return fail("Adapter tidak menyediakan setReady") end
    local ok, result = pcall(adapter.setReady, value == true)
    if not ok or result == false then return fail(ok and "Gagal mengubah status siap" or tostring(result)) end
    state.ready[state.playerId] = value == true or nil
    return true
end

-- Sinyal WebRTC hanya untuk setup peer; paket gameplay harus lewat DataChannel P2P.
function Online.sendSignal(targetPlayerId, signal)
    if state.status ~= "lobby" then return false, "Room belum berada di lobby" end
    if not hasMethod("sendSignal") then return false, "Adapter tidak menyediakan sendSignal" end
    return adapter.sendSignal(targetPlayerId, signal)
end

function Online.sendInput(input)
    if state.status ~= "playing" then return false, "Match online belum dimulai" end
    if not hasMethod("sendInput") then return false, "DataChannel WebRTC belum tersedia" end
    return adapter.sendInput(input)
end

function Online.poll()
    if not hasMethod("poll") then return false, "Adapter tidak menyediakan poll" end
    local ok, events = pcall(adapter.poll)
    if not ok then return fail(tostring(events)) end
    if type(events) ~= "table" then return false, "Event adapter tidak valid" end
    for _, event in ipairs(events) do
        if event.type == "players" then state.players = event.players or {}
        elseif event.type == "ready" then state.ready[event.playerId] = event.value or nil
        elseif event.type == "playing" then state.status = "playing"
        elseif event.type == "host_left" then reset(); state.error = "Host meninggalkan room; room ditutup"
        elseif event.type == "closed" then reset(); state.error = event.reason or "Room ditutup" end
    end
    return true, events
end

function Online.leave()
    if hasMethod("leave") then pcall(adapter.leave) end
    reset()
end

function Online.update(dt)
    if state.status == "offline" or state.status == "error" then return end
    if hasMethod("update") then
        local ok, err = pcall(adapter.update, math.max(0, math.min(tonumber(dt) or 0, 0.1)))
        if not ok then fail(tostring(err)); return end
    end
    Online.poll()
end

return Online

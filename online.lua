-- online.lua
-- Async facade for online room lifecycle. LAN/network.lua is not referenced here.
local Room = require("online_room_async")

local Online = {}
local room

local function fail(message)
    return nil, message
end

function Online.configure(baseUrl, httpDriver, peerTransport, options)
    if type(baseUrl) ~= "string" or not baseUrl:match("^https://") then
        return fail("baseUrl wajib HTTPS")
    end
    if type(httpDriver) ~= "table"
        or type(httpDriver.start) ~= "function"
        or type(httpDriver.poll) ~= "function" then
        return fail("Async HTTP driver tidak tersedia")
    end
    if type(peerTransport) ~= "table"
        or type(peerTransport.available) ~= "function"
        or type(peerTransport.setSignalHandler) ~= "function" then
        return fail("WebRTC peer adapter tidak tersedia")
    end
    if room and room.status ~= "offline" and room.status ~= "error" then
        return fail("Keluar dari room aktif sebelum mengganti konfigurasi")
    end
    if room and type(room.close) == "function" then room:close() end
    local ok, created = pcall(Room.new, baseUrl, httpDriver, peerTransport, options)
    if not ok then return fail("Gagal membuat room online: " .. tostring(created)) end
    room = created
    return true
end

function Online.available()
    return room ~= nil and room:available()
end

function Online.state()
    if not room then
        return {
            status = "offline", role = nil, roomCode = nil, playerId = nil,
            hostId = nil, players = {}, allReady = false, error = nil,
        }
    end
    return room
end

-- Room operations are asynchronous. Each accepts an optional completion callback:
-- callback(success:boolean, error:string|nil).
function Online.createRoom(callback)
    if not room then return fail("Online.configure harus dipanggil terlebih dahulu") end
    return room:create(callback)
end

function Online.joinRoom(code, callback)
    if not room then return fail("Online.configure harus dipanggil terlebih dahulu") end
    return room:join(code, callback)
end

function Online.setReady(value, callback)
    if not room then return fail("Tidak ada konfigurasi online") end
    return room:setReady(value == true, callback)
end

function Online.canStart()
    return room ~= nil and room:canStart()
end

function Online.startMatch()
    if not room then return fail("Tidak ada konfigurasi online") end
    return room:startMatch()
end

function Online.sendGameplay(packet)
    if not room then return fail("Tidak ada konfigurasi online") end
    return room:sendGameplay(packet)
end

function Online.consumeGameplayEvents()
    if not room then return {} end
    return room:consumeGameplayEvents()
end

function Online.update(dt)
    if room then room:update(dt) end
end

function Online.leave(callback)
    if room then return room:leave(callback) end
    if callback then callback(true) end
    return true
end

return Online

-- online.lua
-- Facade tunggal untuk lifecycle room online.
-- Seluruh room/signaling memakai online_room.lua; transport gameplay memakai peer adapter.
-- Modul ini tidak pernah memanggil Net atau mengubah network.lua (LAN).
local Room = require("online_room")

local Online = {}
local room
local config

local function fail(message)
    return nil, message
end

function Online.configure(baseUrl, httpTransport, peerTransport)
    if type(baseUrl) ~= "string" or not baseUrl:match("^https://") then
        return fail("baseUrl wajib HTTPS")
    end
    if type(httpTransport) ~= "table" or type(httpTransport.request) ~= "function" then
        return fail("HTTP transport tidak tersedia")
    end
    if type(peerTransport) ~= "table" or type(peerTransport.available) ~= "function" then
        return fail("WebRTC peer adapter tidak tersedia")
    end
    if room and room.status ~= "offline" and room.status ~= "error" then
        return fail("Keluar dari room aktif sebelum mengganti konfigurasi")
    end
    config = {
        baseUrl = baseUrl,
        httpTransport = httpTransport,
        peerTransport = peerTransport,
    }
    room = Room.new(baseUrl, httpTransport, peerTransport)
    return true
end

function Online.available()
    return room ~= nil and room:available()
end

function Online.state()
    if not room then
        return {
            status = "offline", role = nil, roomCode = nil, playerId = nil,
            players = {}, allReady = false, error = nil,
        }
    end
    return room
end

function Online.createRoom()
    if not room then return fail("Online.configure harus dipanggil terlebih dahulu") end
    return room:create()
end

function Online.joinRoom(code)
    if not room then return fail("Online.configure harus dipanggil terlebih dahulu") end
    return room:join(code)
end

function Online.setReady(value)
    if not room then return fail("Tidak ada konfigurasi online") end
    return room:setReady(value == true)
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

function Online.update(dt)
    if room then room:update(dt) end
end

function Online.leave()
    if room then room:leave() end
end

return Online

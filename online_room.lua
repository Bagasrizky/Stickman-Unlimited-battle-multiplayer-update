-- online_room.lua
-- Orkestrator room online: signaling HTTPS terpisah dari transport gameplay WebRTC.
-- Tidak menggunakan atau mengubah network.lua / Net (LAN).
local Signaling = require("online_signaling")

local Room = {}
Room.__index = Room

local function copyPlayers(players)
    local out = {}
    for i, p in ipairs(players or {}) do
        out[i] = { id = p.id, ready = p.ready == true }
    end
    return out
end

function Room.new(baseUrl, httpTransport, peerTransport)
    assert(type(peerTransport) == "table", "peerTransport wajib disediakan")
    assert(type(peerTransport.available) == "function", "peerTransport.available wajib tersedia")
    assert(type(peerTransport.setSignalHandler) == "function",
        "peerTransport.setSignalHandler wajib tersedia untuk mengirim SDP/ICE lokal")
    local self = setmetatable({
        signaling = Signaling.new(baseUrl, httpTransport),
        peer = peerTransport,
        status = "offline",
        role = nil,
        roomCode = nil,
        playerId = nil,
        players = {},
        allReady = false,
        peers = {},
        lastPoll = 0,
        pollInterval = 0.35,
        error = nil,
    }, Room)
    -- Native WebRTC menghasilkan offer/answer/ICE secara asynchronous.
    -- Semua sinyal keluar dikirim lewat signaling HTTPS, bukan DataChannel.
    self.peer.setSignalHandler(function(targetPlayerId, signalType, payload)
        if not self.signaling:isInRoom() then return nil, "not_in_room" end
        return self.signaling:sendSignal(targetPlayerId, signalType, payload)
    end)
    return self
end

function Room:available()
    local ok, available = pcall(self.peer.available)
    return ok and available == true
end

function Room:_fail(err)
    self.error = tostring(err or "unknown_error")
    -- Kegagalan setelah room dibuat harus melepas peer dan token lokal.
    -- Jika host, leave() juga menutup room di Worker; jika jaringan putus,
    -- kredensial lokal tetap dibersihkan oleh Signaling:leave().
    if self.peer and type(self.peer.closeAll) == "function" then
        pcall(self.peer.closeAll)
    end
    if self.signaling and self.signaling:isInRoom() then
        pcall(function() self.signaling:leave() end)
    end
    self.peers, self.players = {}, {}
    self.roomCode, self.playerId, self.role = nil, nil, nil
    self.allReady, self.lastPoll = false, 0
    self.status = "error"
    return nil, self.error
end

function Room:_applyPlayers(players, allReady)
    self.players = copyPlayers(players)
    self.allReady = allReady == true
end

function Room:create()
    if not self:available() then return self:_fail("WebRTC native bridge belum tersedia") end
    self.status, self.error = "connecting", nil
    local result, err = self.signaling:createRoom()
    if not result then return self:_fail(err) end
    self.role, self.roomCode, self.playerId = "host", result.code, result.playerId
    local state, stateErr = self.signaling:getState()
    if not state then return self:_fail(stateErr) end
    self:_applyPlayers(state.players, state.allReady)
    self.status = "lobby"
    return true
end

function Room:join(code)
    if not self:available() then return self:_fail("WebRTC native bridge belum tersedia") end
    self.status, self.error = "connecting", nil
    local result, err = self.signaling:joinRoom(code)
    if not result then return self:_fail(err) end
    self.role, self.roomCode, self.playerId = "client", self.signaling.roomCode, result.playerId
    local state, stateErr = self.signaling:getState()
    if not state then return self:_fail(stateErr) end
    self:_applyPlayers(state.players, state.allReady)
    self.status = "lobby"
    return true
end

function Room:setReady(value)
    if self.status ~= "lobby" then return self:_fail("Tidak berada di lobby") end
    local result, err = self.signaling:setReady(value == true)
    if not result then return self:_fail(err) end
    self:_applyPlayers(result.players, result.allReady)
    return true
end

function Room:_handleSignals()
    local messages, err = self.signaling:pollSignals()
    if not messages then return self:_fail(err) end
    for _, message in ipairs(messages) do
        if type(message) ~= "table" or type(message.from) ~= "string"
            or (message.type ~= "offer" and message.type ~= "answer" and message.type ~= "ice")
            or message.payload == nil then
            return self:_fail("Format sinyal WebRTC dari server tidak valid")
        end
        if type(self.peer.onSignal) ~= "function" then
            return self:_fail("Native bridge tidak menyediakan onSignal")
        end
        local ok, peerErr = self.peer.onSignal(message.from, message.type, message.payload)
        if ok == false then return self:_fail(peerErr or "WebRTC signal rejected") end
    end
    return true
end

function Room:update(dt)
    if self.status ~= "lobby" and self.status ~= "playing" then return end
    dt = math.max(0, math.min(tonumber(dt) or 0, 0.1))
    self.lastPoll = self.lastPoll + dt
    if self.lastPoll < self.pollInterval then return end
    self.lastPoll = 0

    local state, err = self.signaling:getState()
    if not state then
        if err == "room_closed" then self:leaveLocal("Room sudah ditutup")
        else self:_fail(err) end
        return
    end
    self:_applyPlayers(state.players, state.allReady)

    local ok = self:_handleSignals()
    if not ok then return end

    -- Peer connections dibentuk langsung antarperangkat; signaling server hanya
    -- mengantar SDP/ICE. Adapter wajib menolak fallback TURN/relay.
    if type(self.peer.syncPeers) == "function" then
        local peerOk, peerErr = self.peer.syncPeers(self.players, self.playerId, self.role)
        if peerOk == false then self:_fail(peerErr or "Gagal menyinkronkan peer") end
    end
end

function Room:canStart()
    return self.status == "lobby" and self.role == "host"
        and #self.players >= 2 and #self.players <= 4 and self.allReady
end

function Room:startMatch()
    if not self:canStart() then return self:_fail("Belum semua pemain siap atau jumlah pemain kurang") end
    if type(self.peer.startDataChannels) ~= "function" then
        return self:_fail("Native bridge tidak menyediakan DataChannel")
    end
    local ok, err = self.peer.startDataChannels(self.players, self.playerId)
    if ok == false then return self:_fail(err or "DataChannel belum siap") end
    self.status = "playing"
    return true
end

function Room:sendGameplay(packet)
    if self.status ~= "playing" then return nil, "match_not_started" end
    if type(self.peer.sendData) ~= "function" then return nil, "DataChannel tidak tersedia" end
    -- Fungsi ini mengirim langsung ke peer; jangan diarahkan ke HTTP signaling.
    return self.peer.sendData(packet)
end

function Room:leaveLocal(reason)
    if type(self.peer.closeAll) == "function" then pcall(self.peer.closeAll) end
    self.peers, self.players = {}, {}
    self.signaling.roomCode, self.signaling.playerId = nil, nil
    self.signaling.token, self.signaling.role = nil, nil
    self.status, self.role, self.roomCode, self.playerId = "offline", nil, nil, nil
    self.allReady, self.error, self.lastPoll = false, reason, 0
end

function Room:leave()
    if type(self.peer.closeAll) == "function" then pcall(self.peer.closeAll) end
    local ok, err = self.signaling:leave()
    self:leaveLocal(nil)
    if not ok then return nil, err end
    return true
end

return Room

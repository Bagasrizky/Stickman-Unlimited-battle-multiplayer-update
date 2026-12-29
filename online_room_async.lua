-- online_room_async.lua
-- Asynchronous room orchestration. Kept separate from the legacy room module
-- and the original LAN implementation.
local Signaling = require("online_signaling_async")

local Room = {}
Room.__index = Room

local function copyPlayers(players)
    local out = {}
    for i, player in ipairs(players or {}) do
        out[i] = { id = player.id, ready = player.ready == true, host = player.host == true }
    end
    return out
end

function Room.new(baseUrl, httpDriver, peerTransport, options)
    assert(type(peerTransport) == "table", "peerTransport wajib disediakan")
    assert(type(peerTransport.available) == "function", "peerTransport.available wajib tersedia")
    assert(type(peerTransport.setSignalHandler) == "function",
        "peerTransport.setSignalHandler wajib tersedia")
    local self = setmetatable({
        signaling = Signaling.new(baseUrl, httpDriver, options),
        peer = peerTransport,
        status = "offline", role = nil, roomCode = nil, playerId = nil, hostId = nil,
        players = {}, gameplayEvents = {}, allReady = false, lastPoll = 0, pollInterval = 0.35,
        pollBusy = false, error = nil, closed = false,
    }, Room)

    -- Peer adapter must dispatch this callback from its main-thread event queue.
    peerTransport.setSignalHandler(function(target, signalType, payload)
        if not self.signaling:isInRoom() then return nil, "not_in_room" end
        return self.signaling:sendSignal(target, signalType, payload, function(_, err)
            if err then self:_fail(err) end
        end)
    end)
    return self
end

function Room:available()
    local ok, result = pcall(self.peer.available)
    return ok and result == true
end

function Room:_applyPlayers(players, allReady)
    self.players = copyPlayers(players)
    self.hostId = nil
    for _, player in ipairs(self.players) do
        if player.host or player.id == "p1" then self.hostId = player.id; break end
    end
    self.allReady = allReady == true
end

function Room:_fail(reason)
    self.error = tostring(reason or "unknown_error")
    if type(self.peer.closeAll) == "function" then pcall(self.peer.closeAll) end
    if self.signaling:isInRoom() then
        self.signaling:leave(function() end)
    end
    self.players, self.roomCode, self.playerId, self.role, self.hostId = {}, nil, nil, nil, nil
    self.allReady, self.pollBusy, self.lastPoll = false, false, 0
    self.status = "error"
    return nil, self.error
end

function Room:_loadInitialState(callback)
    self.signaling:getState(function(state, err)
        if not state then self:_fail(err); callback(false, err); return end
        self:_applyPlayers(state.players, state.allReady)
        self.status = "lobby"
        callback(true)
    end)
end

function Room:create(callback)
    if self.closed then return nil, "room_closed" end
    if self.status ~= "offline" and self.status ~= "error" then return nil, "already_active" end
    if not self:available() then return self:_fail("WebRTC native bridge belum tersedia") end
    self.status, self.error = "connecting", nil
    local id, err = self.signaling:createRoom(function(result, requestErr)
        if not result then self:_fail(requestErr); if callback then callback(false, requestErr) end; return end
        self.role, self.roomCode, self.playerId = "host", result.code, result.playerId
        self:_loadInitialState(function(ok, stateErr)
            if callback then callback(ok, stateErr) end
        end)
    end)
    if not id then self.status = "error"; self.error = err; return nil, err end
    return id
end

function Room:join(code, callback)
    if self.closed then return nil, "room_closed" end
    if self.status ~= "offline" and self.status ~= "error" then return nil, "already_active" end
    if not self:available() then return self:_fail("WebRTC native bridge belum tersedia") end
    self.status, self.error = "connecting", nil
    local id, err = self.signaling:joinRoom(code, function(result, requestErr)
        if not result then self:_fail(requestErr); if callback then callback(false, requestErr) end; return end
        self.role, self.roomCode, self.playerId = "client", self.signaling.roomCode, result.playerId
        self:_loadInitialState(function(ok, stateErr)
            if callback then callback(ok, stateErr) end
        end)
    end)
    if not id then self.status = "error"; self.error = err; return nil, err end
    return id
end

function Room:setReady(value, callback)
    if self.status ~= "lobby" then return nil, "not_in_lobby" end
    local id, err = self.signaling:setReady(value == true, function(result, requestErr)
        if not result then self:_fail(requestErr); if callback then callback(false, requestErr) end; return end
        self:_applyPlayers(result.players, result.allReady)
        if callback then callback(true) end
    end)
    return id, err
end

function Room:_processSignals(messages)
    for _, message in ipairs(messages) do
        if type(message) ~= "table" or type(message.from) ~= "string"
            or (message.type ~= "offer" and message.type ~= "answer" and message.type ~= "ice")
            or message.payload == nil then
            return self:_fail("Format sinyal WebRTC tidak valid")
        end
        if type(self.peer.onSignal) ~= "function" then
            return self:_fail("Native bridge tidak menyediakan onSignal")
        end
        local ok, err = self.peer.onSignal(message.from, message.type, message.payload)
        if ok == false then return self:_fail(err or "WebRTC signal rejected") end
    end
    return true
end

function Room:_pollCycle()
    if self.pollBusy or (self.status ~= "lobby" and self.status ~= "playing") then return end
    self.pollBusy = true
    self.signaling:getState(function(state, err)
        if not state then
            self.pollBusy = false
            if err == "room_closed" then self:leaveLocal("Room sudah ditutup") else self:_fail(err) end
            return
        end
        self:_applyPlayers(state.players, state.allReady)
        self.signaling:pollSignals(function(messages, signalErr)
            self.pollBusy = false
            if not messages then self:_fail(signalErr); return end
            -- Create peer handles from the fresh roster before applying offers/ICE.
            if type(self.peer.syncPeers) == "function" then
                local ok, peerErr = self.peer.syncPeers(self.players, self.playerId, self.role)
                if ok == false then self:_fail(peerErr or "Gagal menyinkronkan peer"); return end
            end
            if not self:_processSignals(messages) then return end
        end)
    end)
end

function Room:update(dt)
    if self.closed then return end
    if type(self.peer.update) == "function" then self.peer.update(dt) end
    if type(self.peer.consumeEvents) == "function" then
        local incoming = self.peer.consumeEvents() or {}
        for _, event in ipairs(incoming) do
            if event.type == "gameplay" and type(event.packet) == "table" then
                if self.role == "client" and event.packet.type == "match_start"
                    and event.packet.version == 1 and event.peerId == self.hostId then
                    self.status = "playing"
                end
                self.gameplayEvents[#self.gameplayEvents + 1] = event
            elseif event.type == "closed" or event.type == "error" then
                self.gameplayEvents[#self.gameplayEvents + 1] = event
            else
                self.gameplayEvents[#self.gameplayEvents + 1] = event
            end
        end
    end
    self.signaling:update(dt)
    if self.status ~= "lobby" and self.status ~= "playing" then return end
    dt = math.max(0, math.min(tonumber(dt) or 0, 0.1))
    self.lastPoll = self.lastPoll + dt
    if self.lastPoll >= self.pollInterval then
        self.lastPoll = 0
        self:_pollCycle()
    end
end

function Room:canStart()
    return self.status == "lobby" and self.role == "host"
        and #self.players >= 2 and #self.players <= 4 and self.allReady
end

function Room:startMatch()
    if not self:canStart() then return nil, "not_all_players_ready" end
    if type(self.peer.startDataChannels) ~= "function" then
        return nil, "datachannel_unavailable"
    end
    local ok, err = self.peer.startDataChannels(self.players, self.playerId)
    if ok == false then return nil, err or "DataChannel belum siap" end
    local sent, sendErr = self.peer.sendData({
        version = 1, type = "match_start", roomCode = self.roomCode
    })
    if sent == false or sent == nil then return nil, sendErr or "Gagal memulai pertandingan" end
    self.status = "playing"
    return true
end

function Room:consumeGameplayEvents()
    local events = self.gameplayEvents
    self.gameplayEvents = {}
    return events
end

function Room:sendGameplay(packet)
    if self.status ~= "playing" then return nil, "match_not_started" end
    if type(self.peer.sendData) ~= "function" then return nil, "datachannel_unavailable" end
    return self.peer.sendData(packet)
end

function Room:leaveLocal(reason)
    if type(self.peer.closeAll) == "function" then pcall(self.peer.closeAll) end
    self.players, self.gameplayEvents, self.roomCode, self.playerId, self.role, self.hostId = {}, {}, nil, nil, nil, nil
    self.signaling.roomCode, self.signaling.playerId = nil, nil
    self.signaling.token, self.signaling.role = nil, nil
    self.status, self.allReady, self.pollBusy = "offline", false, false
    self.lastPoll, self.error = 0, reason
end

function Room:leave(callback)
    if type(self.peer.closeAll) == "function" then pcall(self.peer.closeAll) end
    local id, err = self.signaling:leave(function(ok, leaveErr)
        self:leaveLocal(nil)
        if callback then callback(ok, leaveErr) end
    end)
    if id == true then self:leaveLocal(nil); if callback then callback(true) end end
    return id, err
end

function Room:close()
    if self.closed then return end
    self.closed = true
    if type(self.peer.closeAll) == "function" then pcall(self.peer.closeAll) end
    self.signaling:close()
    self:leaveLocal(nil)
end

return Room

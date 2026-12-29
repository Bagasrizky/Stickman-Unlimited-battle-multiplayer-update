-- online_game_session.lua
-- Host-authoritative gameplay bridge between online_room_async and the
-- existing game's simulation callbacks. This module does not touch LAN code.
local Protocol = require("online_protocol")

local Session = {}
Session.__index = Session

local function playerNumber(id)
    if type(id) ~= "string" then return nil end
    local n = tonumber(id:match("^p([1-4])$"))
    return n
end

function Session.new(room, matchId, localPlayerId, role, players, options)
    assert(type(room) == "table" and type(room.sendGameplay) == "function",
        "online room wajib tersedia")
    assert(type(matchId) == "string" and #matchId >= 1 and #matchId <= 64,
        "matchId tidak valid")
    assert(type(localPlayerId) == "number" and localPlayerId >= 1
        and localPlayerId <= 4 and localPlayerId % 1 == 0, "localPlayerId tidak valid")
    assert(role == "host" or role == "client", "role tidak valid")
    local ids, hostId = {}, nil
    for _, player in ipairs(players or {}) do
        local number = playerNumber(player.id)
        if number then ids[player.id] = number end
        if player.host or player.id == "p1" then hostId = player.id end
    end
    assert(hostId, "host_not_found")
    return setmetatable({
        room = room, matchId = matchId, role = role, localPlayerId = localPlayerId,
        playerNumbers = ids, hostId = hostId,
        protocol = Protocol.newSession(matchId, localPlayerId, role),
        tick = 0, snapshotTimer = 0, inputTimer = 0,
        snapshotInterval = (options and options.snapshotInterval) or 0.05,
        inputInterval = (options and options.inputInterval) or (1 / 30),
        closed = false, lastError = nil,
    }, Session)
end

function Session:_receive(applyInput, applyFrame)
    for _, event in ipairs(self.room:consumeGameplayEvents()) do
        if event.type == "gameplay" and type(event.packet) == "table" then
            if self.role == "host" and event.packet.type == "input" then
                local sender = self.playerNumbers[event.peerId]
                local accepted, err = Protocol.acceptInput(self.protocol, event.packet, sender)
                if accepted then
                    if applyInput then applyInput(accepted) end
                else
                    self.lastError = err
                end
            elseif self.role == "client" and event.peerId == self.hostId
                and event.packet.type == "snapshot" then
                local frame, tickOrError = Protocol.acceptSnapshot(
                    self.protocol, event.packet, self.playerNumbers[self.hostId])
                if frame then
                    if applyFrame then applyFrame(frame, tickOrError) end
                else
                    self.lastError = tickOrError
                end
            end
        elseif event.type == "closed" or event.type == "error" then
            self.lastError = event.error or event.type
        end
    end
end

function Session:update(dt, input, getFrame, applyInput, applyFrame)
    if self.closed then return nil, "session_closed" end
    self:_receive(applyInput, applyFrame)
    dt = math.max(0, math.min(tonumber(dt) or 0, 0.1))
    if self.role == "client" and type(input) == "table" then
        self.inputTimer = self.inputTimer + dt
        if self.inputTimer >= self.inputInterval then
            self.inputTimer = self.inputTimer % self.inputInterval
            local packet = Protocol.makeInput(self.protocol, input.dx or 0, input.dy or 0,
                input.skill == true, input.actions or {})
            local ok, err = self.room:sendGameplay(packet)
            if not ok then self.lastError = err; return nil, err end
        end
    elseif self.role == "host" and type(getFrame) == "function" then
        self.snapshotTimer = self.snapshotTimer + dt
        if self.snapshotTimer >= self.snapshotInterval then
            self.snapshotTimer = self.snapshotTimer % self.snapshotInterval
            self.tick = self.tick + 1
            local frame = getFrame()
            if type(frame) ~= "table" then return nil, "invalid_authoritative_frame" end
            local packet = Protocol.makeSnapshot(self.protocol, frame, self.tick)
            local ok, err = self.room:sendGameplay(packet)
            if not ok then self.lastError = err; return nil, err end
        end
    end
    return true
end

function Session:close()
    self.closed = true
    self.playerNumbers = {}
end

return Session

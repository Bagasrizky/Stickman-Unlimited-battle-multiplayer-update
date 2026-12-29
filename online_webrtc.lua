-- online_webrtc.lua
-- Lua adapter for the native libdatachannel module. Gameplay packets are JSON
-- over direct reliable DataChannels; signaling is exchanged out-of-band by copy/paste.
local Json = require("online_json")

local Adapter = {}
local function validPlayerId(id) return type(id) == "string" and id:match("^p[1-4]$") ~= nil end
Adapter.__index = Adapter

function Adapter.new(native, iceServers)
    assert(type(native) == "table", "webrtc_native module wajib tersedia")
    local required = { "available", "setSignalHandler", "createPeer", "onSignal",
        "pollEvents", "sendData", "isOpen", "closePeer", "closeAll" }
    for _, name in ipairs(required) do
        assert(type(native[name]) == "function", "webrtc_native." .. name .. " wajib tersedia")
    end
    local self = setmetatable({
        native = native, iceServers = iceServers or { "stun:stun.l.google.com:19302" },
        signalHandler = nil, peerIds = {}, hostId = nil, localId = nil, role = nil,
        events = {}, closed = false,
    }, Adapter)
    self.available = function() return Adapter.available(self) end
    self.setSignalHandler = function(fn) return Adapter.setSignalHandler(self, fn) end
    self.syncPeers = function(players, localId, role) return Adapter.syncPeers(self, players, localId, role) end
    self.startDataChannels = function(players, localId) return Adapter.startDataChannels(self, players, localId) end
    self.onSignal = function(peerId, kind, payload) return Adapter.onSignal(self, peerId, kind, payload) end
    self.update = function(dt) return Adapter.update(self, dt) end
    self.sendData = function(packet, peerId) return Adapter.sendData(self, packet, peerId) end
    self.consumeEvents = function() return Adapter.consumeEvents(self) end
    self.closeAll = function() return Adapter.closeAll(self) end
    return self
end

function Adapter.available(self)
    if self.closed then return false end
    local ok, value = pcall(self.native.available)
    return ok and value == true
end

function Adapter.setSignalHandler(self, fn)
    assert(type(fn) == "function", "signal_handler_required")
    self.signalHandler = fn
    return self.native.setSignalHandler(function(peerId, kind, payload)
        if self.signalHandler and not self.closed then
            local ok, err = self.signalHandler(peerId, kind, payload)
            if ok == false then self.events[#self.events + 1] = { type = "signal_error", peerId = peerId, error = err } end
        end
    end)
end

function Adapter.syncPeers(self, players, localId, role)
    if self.closed then return nil, "transport_closed" end
    if type(players) ~= "table" or not validPlayerId(localId)
        or (role ~= "host" and role ~= "client") then return nil, "invalid_peer_roster" end
    local roster, count, hostCount = {}, 0, 0
    for _, player in ipairs(players) do
        if type(player) ~= "table" or not validPlayerId(player.id) or roster[player.id] then
            return nil, "invalid_peer_roster"
        end
        roster[player.id] = player
        count = count + 1
        if player.id == "p1" or player.host == true then
            hostCount = hostCount + 1
            if player.id ~= "p1" then return nil, "host_must_be_p1" end
        end
    end
    if count < 2 or count > 4 or hostCount ~= 1 or not roster[localId] then
        return nil, "invalid_peer_roster"
    end
    if role == "host" and localId ~= "p1" then return nil, "host_must_be_p1" end
    if role == "client" and (localId == "p1" or not roster.p1) then return nil, "host_not_found" end
    local desired, hostId = {}, "p1"
    if role == "host" then
        for peerId in pairs(roster) do if peerId ~= localId then desired[peerId] = true end end
    else
        desired[hostId] = true
    end
    for peerId in pairs(self.peerIds) do
        if not desired[peerId] then self.native.closePeer(peerId); self.peerIds[peerId] = nil end
    end
    for peerId in pairs(desired) do
        if not self.peerIds[peerId] then
            local ok, err = self.native.createPeer(peerId, role == "host", self.iceServers)
            if ok ~= true then return nil, err or "peer_create_failed" end
            self.peerIds[peerId] = true
        end
    end
    self.localId, self.role, self.hostId = localId, role, hostId
    return true
end
function Adapter.startDataChannels(self, players, localId)
    if self.closed then return nil, "transport_closed" end
    if localId ~= self.localId then return nil, "local_player_mismatch" end
    local count = 0
    for peerId in pairs(self.peerIds) do
        count = count + 1
        if not self.native.isOpen(peerId) then return false, "datachannel_not_ready" end
    end
    if count == 0 then return false, "no_remote_players" end
    return true
end

function Adapter.onSignal(self, peerId, kind, payload)
    if self.closed or not self.peerIds[peerId] then return nil, "unknown_peer" end
    return self.native.onSignal(peerId, kind, payload)
end

function Adapter.update(self, dt)
    if self.closed then return end
    local ok, events = pcall(self.native.pollEvents)
    if not ok or type(events) ~= "table" then
        self.events[#self.events + 1] = { type = "native_error", error = "webrtc_poll_failed" }
        return
    end
    for _, event in ipairs(events) do
        if type(event) == "table" then
            if event.type == "data" and type(event.data) == "string" then
                local packet, err = Json.decode(event.data)
                if packet then
                    self.events[#self.events + 1] = { type = "gameplay", peerId = event.peerId, packet = packet }
                else
                    self.events[#self.events + 1] = { type = "invalid_packet", peerId = event.peerId, error = err }
                end
            else
                self.events[#self.events + 1] = event
            end
        end
    end
end

function Adapter.sendData(self, packet, targetPeerId)
    if self.closed then return nil, "transport_closed" end
    if targetPeerId ~= nil and not self.peerIds[targetPeerId] then return nil, "unknown_peer" end
    local ok, encoded = pcall(Json.encode, packet)
    if not ok then return nil, "packet_encode_failed" end
    local sent = 0
    for peerId in pairs(self.peerIds) do
        if (targetPeerId == nil or peerId == targetPeerId) and self.native.isOpen(peerId) then
            local accepted, err = self.native.sendData(peerId, encoded)
            if accepted ~= true then return nil, err or "send_failed" end
            sent = sent + 1
        end
    end
    if sent == 0 then return nil, targetPeerId and "datachannel_not_open" or "no_open_datachannels" end
    return true
end

function Adapter.consumeEvents(self)
    local events = self.events
    self.events = {}
    return events
end

function Adapter.closeAll(self)
    if self.closed then return end
    self.peerIds, self.events = {}, {}
    self.closed = true
    self.hostId, self.localId, self.role = nil, nil, nil
    self.native.closeAll()
end

return Adapter

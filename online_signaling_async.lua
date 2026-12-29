-- online_signaling_async.lua
-- Asynchronous signaling client. The existing synchronous module remains untouched.
-- All callbacks are delivered by Queue:update(), never from a native network thread.
local Queue = require("online_http_queue")

local Signaling = {}
Signaling.__index = Signaling

local function validCode(code)
    return type(code) == "string" and #code == 6 and code:match("^[A-Z0-9]+$") ~= nil
end

local function safePath(code, suffix)
    return "/rooms/" .. code .. (suffix and ("/" .. suffix) or "")
end

function Signaling.new(baseUrl, driver, options)
    assert(type(baseUrl) == "string" and baseUrl:match("^https://"), "baseUrl wajib HTTPS")
    assert(type(driver) == "table", "native HTTP driver wajib tersedia")
    return setmetatable({
        baseUrl = baseUrl:gsub("/+$", ""),
        queue = Queue.new(driver, options),
        roomCode = nil, playerId = nil, token = nil, role = nil,
        closed = false,
    }, Signaling)
end

function Signaling:update(dt)
    if not self.closed then self.queue:update(dt) end
end

function Signaling:_request(method, path, body, callback)
    if self.closed then return nil, "transport_closed" end
    if type(callback) ~= "function" then return nil, "callback_required" end
    return self.queue:request(method, self.baseUrl .. path, body, function(ok, status, payload, err)
        if not ok then callback(nil, err or "network_error", status); return end
        if type(payload) ~= "table" then callback(nil, "invalid_server_response", status); return end
        callback(payload, nil, status)
    end)
end

function Signaling:_auth(body)
    if not self.token then return nil, "not_in_room" end
    body = body or {}
    body.token = self.token
    return body
end

function Signaling:createRoom(callback)
    if type(callback) ~= "function" then return nil, "callback_required" end
    if self.roomCode then return nil, "already_in_room" end
    return self:_request("POST", "/rooms", {}, function(result, err, status)
        if not result then callback(nil, err, status); return end
        if not validCode(result.code) or type(result.playerId) ~= "string"
            or type(result.token) ~= "string" then
            callback(nil, "invalid_create_response", status); return
        end
        self.roomCode, self.playerId, self.token, self.role = result.code,
            result.playerId, result.token, "host"
        callback(result, nil, status)
    end)
end

function Signaling:joinRoom(code, callback)
    if type(callback) ~= "function" then return nil, "callback_required" end
    if self.roomCode then return nil, "already_in_room" end
    code = type(code) == "string" and code:upper() or ""
    if not validCode(code) then return nil, "invalid_room_code" end
    return self:_request("POST", safePath(code, "join"), {}, function(result, err, status)
        if not result then callback(nil, err, status); return end
        if type(result.playerId) ~= "string" or type(result.token) ~= "string" then
            callback(nil, "invalid_join_response", status); return
        end
        self.roomCode, self.playerId, self.token, self.role = code,
            result.playerId, result.token, "client"
        callback(result, nil, status)
    end)
end

function Signaling:getState(callback)
    if not self.roomCode then return nil, "not_in_room" end
    return self:_request("GET", safePath(self.roomCode), nil, callback)
end

function Signaling:setReady(value, callback)
    if type(value) ~= "boolean" then return nil, "ready_must_be_boolean" end
    local body, err = self:_auth({ ready = value })
    if not body then return nil, err end
    return self:_request("POST", safePath(self.roomCode, "ready"), body, callback)
end

function Signaling:sendSignal(targetPlayerId, signalType, payload, callback)
    if type(targetPlayerId) ~= "string" or targetPlayerId == self.playerId then
        return nil, "invalid_target"
    end
    if signalType ~= "offer" and signalType ~= "answer" and signalType ~= "ice" then
        return nil, "invalid_signal_type"
    end
    if payload == nil then return nil, "missing_signal_payload" end
    local body, err = self:_auth({ to = targetPlayerId, type = signalType, payload = payload })
    if not body then return nil, err end
    return self:_request("POST", safePath(self.roomCode, "signal"), body, callback)
end

function Signaling:pollSignals(callback)
    local body, err = self:_auth({})
    if not body then return nil, err end
    return self:_request("POST", safePath(self.roomCode, "poll"), body, function(result, requestErr, status)
        if not result then callback(nil, requestErr, status); return end
        if type(result.messages) ~= "table" then
            callback(nil, "invalid_signal_queue", status); return
        end
        callback(result.messages, nil, status)
    end)
end

function Signaling:leave(callback)
    if not self.roomCode then
        if callback then callback(true) end
        return true
    end
    local body, err = self:_auth({})
    if not body then return nil, err end
    local requestId, requestErr = self:_request("POST", safePath(self.roomCode, "leave"), body,
        function(result, responseErr, status)
            self.roomCode, self.playerId, self.token, self.role = nil, nil, nil, nil
            if callback then callback(result ~= nil, responseErr, status) end
        end)
    return requestId, requestErr
end

function Signaling:isInRoom()
    return self.roomCode ~= nil and not self.closed
end

function Signaling:close()
    if self.closed then return end
    self.closed = true
    self.queue:close()
    self.roomCode, self.playerId, self.token, self.role = nil, nil, nil, nil
end

return Signaling

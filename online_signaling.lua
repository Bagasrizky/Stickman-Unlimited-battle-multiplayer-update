-- online_signaling.lua
-- HTTP client untuk layanan room/signaling. Tidak menyentuh network.lua (LAN)
-- dan tidak mengirim data gameplay. Transport HTTP/JSON disediakan oleh platform.
local Signaling = {}
Signaling.__index = Signaling

local function validCode(code)
    return type(code) == "string" and #code == 6 and code:match("^[A-Z0-9]+$") ~= nil
end

local function safePath(code, suffix)
    return "/rooms/" .. code .. (suffix and ("/" .. suffix) or "")
end

function Signaling.new(baseUrl, transport)
    assert(type(baseUrl) == "string" and baseUrl:match("^https://"), "baseUrl wajib HTTPS")
    assert(type(transport) == "table" and type(transport.request) == "function",
        "transport.request(method, path, body) wajib tersedia")
    return setmetatable({
        baseUrl = baseUrl:gsub("/+$", ""),
        transport = transport,
        roomCode = nil,
        playerId = nil,
        token = nil,
        role = nil,
        closed = false,
    }, Signaling)
end

function Signaling:_request(method, path, body)
    local ok, status, payload = pcall(self.transport.request, method, self.baseUrl .. path, body)
    if not ok then return nil, "network_error: " .. tostring(status) end
    if type(status) ~= "number" then return nil, "invalid_http_response" end
    if status < 200 or status >= 300 then
        local message = type(payload) == "table" and payload.error or ("http_" .. status)
        return nil, tostring(message), status
    end
    if type(payload) ~= "table" then return nil, "invalid_server_response" end
    return payload
end

function Signaling:_auth(body)
    if not self.token then return nil, "not_in_room" end
    body = body or {}
    body.token = self.token
    return body
end

function Signaling:createRoom()
    if self.roomCode then return nil, "already_in_room" end
    local result, err = self:_request("POST", "/rooms", {})
    if not result then return nil, err end
    if not validCode(result.code) or type(result.playerId) ~= "string" or type(result.token) ~= "string" then
        return nil, "invalid_create_response"
    end
    self.roomCode, self.playerId, self.token, self.role = result.code, result.playerId, result.token, "host"
    self.closed = false
    return result
end

function Signaling:joinRoom(code)
    if self.roomCode then return nil, "already_in_room" end
    code = type(code) == "string" and code:upper() or ""
    if not validCode(code) then return nil, "invalid_room_code" end
    local result, err = self:_request("POST", safePath(code, "join"), {})
    if not result then return nil, err end
    if type(result.playerId) ~= "string" or type(result.token) ~= "string" then
        return nil, "invalid_join_response"
    end
    self.roomCode, self.playerId, self.token, self.role = code, result.playerId, result.token, "client"
    self.closed = false
    return result
end

function Signaling:getState()
    if not self.roomCode then return nil, "not_in_room" end
    return self:_request("GET", safePath(self.roomCode))
end

function Signaling:setReady(value)
    if type(value) ~= "boolean" then return nil, "ready_must_be_boolean" end
    local body, err = self:_auth({ ready = value })
    if not body then return nil, err end
    return self:_request("POST", safePath(self.roomCode, "ready"), body)
end

-- Hanya SDP/ICE untuk membentuk koneksi peer. Bukan kanal paket gameplay.
function Signaling:sendSignal(targetPlayerId, signalType, payload)
    if type(targetPlayerId) ~= "string" or targetPlayerId == self.playerId then
        return nil, "invalid_target"
    end
    if signalType ~= "offer" and signalType ~= "answer" and signalType ~= "ice" then
        return nil, "invalid_signal_type"
    end
    if payload == nil then return nil, "missing_signal_payload" end
    local body, err = self:_auth({ to = targetPlayerId, type = signalType, payload = payload })
    if not body then return nil, err end
    return self:_request("POST", safePath(self.roomCode, "signal"), body)
end

function Signaling:pollSignals()
    local body, err = self:_auth({})
    if not body then return nil, err end
    local result, requestErr = self:_request("POST", safePath(self.roomCode, "poll"), body)
    if not result then return nil, requestErr end
    if type(result.messages) ~= "table" then return nil, "invalid_signal_queue" end
    return result.messages
end

function Signaling:leave()
    if not self.roomCode then return true end
    local body = self:_auth({})
    local result, err = self:_request("POST", safePath(self.roomCode, "leave"), body)
    -- Bersihkan kredensial lokal meski koneksi putus; token tidak dipakai ulang.
    self.roomCode, self.playerId, self.token, self.role = nil, nil, nil, nil
    self.closed = true
    if not result then return nil, err end
    return true
end

function Signaling:isInRoom()
    return self.roomCode ~= nil and not self.closed
end

return Signaling

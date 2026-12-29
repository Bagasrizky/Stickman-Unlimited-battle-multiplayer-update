-- native_http.lua
-- Converts the low-level Android native_http_c JSON-string API into the
-- table-based API expected by online_native_http_driver.lua.
-- jsonCodec is injected so the game can use its already-vendored JSON library.
local NativeHttp = {}
NativeHttp.__index = NativeHttp

local function validCodec(codec)
    return type(codec) == "table"
        and type(codec.encode) == "function"
        and type(codec.decode) == "function"
end

function NativeHttp.new(native, jsonCodec)
    assert(type(native) == "table", "native_http_c module wajib berupa table")
    assert(type(native.start) == "function", "native_http_c.start wajib tersedia")
    assert(type(native.poll) == "function", "native_http_c.poll wajib tersedia")
    assert(type(native.cancel) == "function", "native_http_c.cancel wajib tersedia")
    assert(type(native.close) == "function", "native_http_c.close wajib tersedia")
    assert(validCodec(jsonCodec), "JSON codec wajib menyediakan encode/decode")
    local self = setmetatable({ native = native, json = jsonCodec, closed = false }, NativeHttp)
    -- Expose bound dot-call functions to match online_native_http_driver.lua.
    self.start = function(id, method, url, body) return NativeHttp.start(self, id, method, url, body) end
    self.poll = function() return NativeHttp.poll(self) end
    self.cancel = function(id) return NativeHttp.cancel(self, id) end
    self.close = function() return NativeHttp.close(self) end
    return self
end

function NativeHttp.start(self, id, method, url, body)
    if self.closed then return false, "driver_closed" end
    if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return false, "invalid_request_id" end
    if method ~= "GET" and method ~= "POST" then return false, "unsupported_method" end
    if type(url) ~= "string" or not url:match("^https://") then return false, "https_required" end
    if body ~= nil and type(body) ~= "table" then return false, "body_must_be_table" end

    local encoded = "{}"
    if body ~= nil then
        local ok, value = pcall(self.json.encode, body)
        if not ok or type(value) ~= "string" then return false, "json_encode_failed" end
        encoded = value
    end
    local ok, accepted, reason = pcall(self.native.start, id, method, url, encoded)
    if not ok then return false, "native_start_error" end
    if accepted ~= true then return false, tostring(reason or "native_request_rejected") end
    return true
end

function NativeHttp.poll(self)
    if self.closed then return {} end
    local ok, raw, reason = pcall(self.native.poll)
    if not ok then error("native_poll_error") end
    if type(raw) ~= "string" then error(tostring(reason or "native_poll_invalid_result")) end

    local decodedOk, events, decodeError = pcall(self.json.decode, raw)
    if not decodedOk or type(events) ~= "table" then
        error("native_poll_invalid_json: " .. tostring(decodeError or events))
    end
    local safe = {}
    for _, event in ipairs(events) do
        if type(event) ~= "table" or type(event.id) ~= "number"
            or event.id < 1 or event.id % 1 ~= 0 then
            error("native_event_invalid")
        end
        safe[#safe + 1] = event
    end
    return safe
end

function NativeHttp.cancel(self, id)
    if self.closed then return false end
    local ok, result = pcall(self.native.cancel, id)
    return ok and result == true
end

function NativeHttp.close(self)
    if self.closed then return end
    self.closed = true
    pcall(self.native.close)
end

return NativeHttp

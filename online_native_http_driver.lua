-- online_native_http_driver.lua
-- Adapter between online_http_queue.lua and the platform's native HTTPS module.
-- The native module must implement genuinely asynchronous I/O; this adapter
-- does not perform network access and deliberately contains no blocking fallback.
local Driver = {}
Driver.__index = Driver

local function isHttps(url)
    return type(url) == "string" and url:match("^https://") ~= nil
end

function Driver.new(native)
    assert(type(native) == "table", "native HTTPS module wajib berupa table")
    assert(type(native.start) == "function", "native.start wajib tersedia")
    assert(type(native.poll) == "function", "native.poll wajib tersedia")
    assert(type(native.cancel) == "function", "native.cancel wajib tersedia")
    assert(type(native.close) == "function", "native.close wajib tersedia")
    local self = setmetatable({ native = native, closed = false }, Driver)
    -- online_http_queue expects a dot-call driver contract: start(id, ...).
    self.start = function(id, method, url, body) return Driver.start(self, id, method, url, body) end
    self.poll = function() return Driver.poll(self) end
    self.cancel = function(id) return Driver.cancel(self, id) end
    self.close = function() return Driver.close(self) end
    return self
end

function Driver:start(id, method, url, body)
    if self.closed then return false, "driver_closed" end
    if type(id) ~= "number" or id < 1 then return false, "invalid_request_id" end
    if method ~= "GET" and method ~= "POST" then return false, "unsupported_method" end
    if not isHttps(url) then return false, "https_required" end
    if body ~= nil and type(body) ~= "table" then return false, "body_must_be_table" end
    -- Native start MUST enqueue and return immediately; it serializes JSON,
    -- performs HTTPS off-thread, then publishes a completion for poll().
    local ok, accepted, reason = pcall(self.native.start, id, method, url, body)
    if not ok then return false, "native_start_error: " .. tostring(accepted) end
    if accepted ~= true then return false, tostring(reason or "native_request_rejected") end
    return true
end

function Driver:poll()
    if self.closed then return {} end
    local ok, events = pcall(self.native.poll)
    if not ok then error("native_poll_error: " .. tostring(events)) end
    if type(events) ~= "table" then error("native_poll_must_return_table") end
    local safe = {}
    for _, event in ipairs(events) do
        if type(event) ~= "table" or type(event.id) ~= "number" then
            error("native_event_invalid")
        end
        safe[#safe + 1] = event
    end
    return safe
end

function Driver:cancel(id)
    if self.closed then return false end
    local ok, result = pcall(self.native.cancel, id)
    return ok and result ~= false
end

function Driver:close()
    if self.closed then return end
    self.closed = true
    pcall(self.native.close)
end

return Driver

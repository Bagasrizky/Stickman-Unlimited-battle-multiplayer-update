-- online_http_queue.lua
-- Main-thread completion queue for a genuinely asynchronous HTTPS driver.
-- The driver must never block in start() or poll(); callbacks run only from update().
local Queue = {}
Queue.__index = Queue

local function isHttps(url)
    return type(url) == "string" and url:match("^https://") ~= nil
end

function Queue.new(driver, options)
    assert(type(driver) == "table", "driver wajib berupa table")
    assert(type(driver.start) == "function", "driver.start wajib tersedia")
    assert(type(driver.poll) == "function", "driver.poll wajib tersedia")
    options = options or {}
    return setmetatable({
        driver = driver,
        nextId = 0,
        pending = {},
        timeout = math.max(1, tonumber(options.timeout) or 15),
        maxPending = math.max(1, math.floor(tonumber(options.maxPending) or 8)),
        closed = false,
        lastError = nil,
    }, Queue)
end

function Queue:request(method, url, body, callback)
    if self.closed then return nil, "transport_closed" end
    if not isHttps(url) then return nil, "https_required" end
    if method ~= "GET" and method ~= "POST" then return nil, "unsupported_method" end
    if type(callback) ~= "function" then return nil, "callback_required" end

    local count = 0
    for _ in pairs(self.pending) do count = count + 1 end
    if count >= self.maxPending then return nil, "too_many_pending_requests" end

    self.nextId = self.nextId + 1
    local id = self.nextId
    local ok, accepted, reason = pcall(self.driver.start, id, method, url, body)
    if not ok then return nil, "driver_start_error: " .. tostring(accepted) end
    if accepted ~= true then return nil, tostring(reason or "request_rejected") end

    self.pending[id] = { callback = callback, elapsed = 0 }
    return id
end

local function deliver(entry, ok, status, payload, err)
    local callbackOk, callbackErr = pcall(entry.callback, ok, status, payload, err)
    return callbackOk, callbackErr
end

function Queue:update(dt)
    if self.closed then return end
    dt = math.max(0, math.min(tonumber(dt) or 0, 1))

    local pollOk, events = pcall(self.driver.poll)
    if not pollOk then
        self.lastError = "driver_poll_error: " .. tostring(events)
        events = {}
    end
    if type(events) ~= "table" then events = {} end

    for _, event in ipairs(events) do
        if type(event) == "table" and type(event.id) == "number" then
            local entry = self.pending[event.id]
            if entry then
                self.pending[event.id] = nil
                if event.error ~= nil then
                    deliver(entry, false, tonumber(event.status), nil, tostring(event.error))
                elseif type(event.status) ~= "number" or type(event.payload) ~= "table" then
                    deliver(entry, false, tonumber(event.status), nil, "invalid_http_response")
                elseif event.status < 200 or event.status >= 300 then
                    local message = event.payload.error or ("http_" .. event.status)
                    deliver(entry, false, event.status, event.payload, tostring(message))
                else
                    deliver(entry, true, event.status, event.payload, nil)
                end
            end
        end
    end

    local expired = {}
    for id, entry in pairs(self.pending) do
        entry.elapsed = entry.elapsed + dt
        if entry.elapsed >= self.timeout then expired[#expired + 1] = id end
    end
    for _, id in ipairs(expired) do
        local entry = self.pending[id]
        self.pending[id] = nil
        if type(self.driver.cancel) == "function" then pcall(self.driver.cancel, id) end
        deliver(entry, false, nil, nil, "request_timeout")
    end
end

function Queue:cancel(id)
    local entry = self.pending[id]
    if not entry then return false end
    self.pending[id] = nil
    if type(self.driver.cancel) == "function" then pcall(self.driver.cancel, id) end
    deliver(entry, false, nil, nil, "request_cancelled")
    return true
end

function Queue:close()
    if self.closed then return end
    self.closed = true
    local ids = {}
    for id in pairs(self.pending) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local entry = self.pending[id]
        self.pending[id] = nil
        if type(self.driver.cancel) == "function" then pcall(self.driver.cancel, id) end
        deliver(entry, false, nil, nil, "transport_closed")
    end
    if type(self.driver.close) == "function" then pcall(self.driver.close) end
end

return Queue

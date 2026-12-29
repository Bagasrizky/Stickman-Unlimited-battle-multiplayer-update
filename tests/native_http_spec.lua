package.path = "./?.lua;../?.lua;" .. package.path

local NativeHttp = require("native_http")
local Driver = require("online_native_http_driver")
local encodedBody
local native = {
    start = function(id, method, url, body) encodedBody = body; return true end,
    poll = function() return '[{"id":7,"status":200,"payload":{"ok":true}}]' end,
    cancel = function() return true end,
    close = function() end,
}
local codec = {
    encode = function(value)
        assert(value.room == "ABC123")
        return '{"room":"ABC123"}'
    end,
    decode = function(value)
        assert(type(value) == "string")
        return { { id = 7, status = 200, payload = { ok = true } } }
    end,
}
local wrapped = NativeHttp.new(native, codec)
local ok, reason = wrapped.start(7, "POST", "https://example.invalid/rooms", { room = "ABC123" })
assert(ok == true, reason)
assert(encodedBody == '{"room":"ABC123"}')
local events = wrapped.poll()
assert(#events == 1 and events[1].id == 7 and events[1].payload.ok == true)
assert(wrapped.cancel(7) == true)
wrapped.close()
assert(wrapped.start(8, "GET", "https://example.invalid/state", nil) == false)

-- Verify the exact adapter stack used by the game: C module -> wrapper -> queue driver.
local native2 = {
    start = function() return true end,
    poll = function() return '[{"id":11,"status":200,"payload":{"room":"ABC123"}}]' end,
    cancel = function() return true end,
    close = function() end,
}
local codec2 = {
    encode = codec.encode,
    decode = function(raw)
        assert(raw:find('"id":11', 1, true))
        return { { id = 11, status = 200, payload = { room = "ABC123" } } }
    end,
}
local wrapped2 = NativeHttp.new(native2, codec2)
local driver = Driver.new(wrapped2)
assert(driver.start(11, "GET", "https://example.invalid/rooms/ABC123"))
local driverEvents = driver.poll()
assert(#driverEvents == 1 and driverEvents[1].id == 11 and driverEvents[1].payload.room == "ABC123")
driver.close()

local badNative = {
    start = function() return true end,
    poll = function() return "not-json" end,
    cancel = function() return true end,
    close = function() end,
}
local badCodec = { encode = codec.encode, decode = function() return nil, "bad json" end }
local bad = NativeHttp.new(badNative, badCodec)
assert(pcall(bad.poll) == false)
print("native_http_spec: ok")

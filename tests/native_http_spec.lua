package.path = "./?.lua;../?.lua;" .. package.path

local NativeHttp = require("native_http")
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
local ok, reason = wrapped:start(7, "POST", "https://example.invalid/rooms", { room = "ABC123" })
assert(ok == true, reason)
assert(encodedBody == '{"room":"ABC123"}')
local events = wrapped:poll()
assert(#events == 1 and events[1].id == 7 and events[1].payload.ok == true)
assert(wrapped:cancel(7) == true)
wrapped:close()
assert(wrapped:start(8, "GET", "https://example.invalid/state", nil) == false)

local badNative = {
    start = function() return true end,
    poll = function() return "not-json" end,
    cancel = function() return true end,
    close = function() end,
}
local badCodec = { encode = codec.encode, decode = function() return nil, "bad json" end }
local bad = NativeHttp.new(badNative, badCodec)
assert(pcall(bad.poll, bad) == false)
print("native_http_spec: ok")

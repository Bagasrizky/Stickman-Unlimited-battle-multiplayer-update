-- online_android_http.lua
-- Creates the asynchronous HTTP driver for Android LÖVE builds.
-- The native module is intentionally named native_http_c so it cannot
-- shadow the Lua native_http.lua JSON/table wrapper.
local NativeHttp = require("native_http")
local Json = require("online_json")
local Driver = require("online_native_http_driver")

local M = {}

function M.new()
    local native = require("native_http_c")
    local wrapped = NativeHttp.new(native, Json)
    return Driver.new(wrapped)
end

return M

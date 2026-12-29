-- Run with the target LuaJIT runtime and the compiled module on package.cpath.
local native = require("webrtc_native")
assert(type(native) == "table", "module must return a table")
local required = {
  "available", "setSignalHandler", "createPeer", "onSignal", "pollEvents",
  "sendData", "isOpen", "closePeer", "closeAll",
}
for _, name in ipairs(required) do
  assert(type(native[name]) == "function", "missing native function: " .. name)
end
assert(native.available() == true, "native module reports unavailable")
assert(native.setSignalHandler(function() end) == true, "signal handler registration failed")
assert(type(native.pollEvents()) == "table", "pollEvents must return a table")
native.setSignalHandler(nil)
native.closeAll()
print("webrtc_native module-load smoke test: PASS")

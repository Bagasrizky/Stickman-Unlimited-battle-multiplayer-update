-- Native module load/API smoke test. Does not test network connectivity.
local native = require("webrtc_native")
assert(type(native) == "table")
assert(native.available() == true)
for _, name in ipairs({
    "setSignalHandler", "createPeer", "onSignal", "pollEvents",
    "sendData", "isOpen", "closePeer", "closeAll",
}) do
    assert(type(native[name]) == "function", "missing native API: " .. name)
end
assert(native.closeAll() == nil)
print("webrtc_native load/API smoke test passed")

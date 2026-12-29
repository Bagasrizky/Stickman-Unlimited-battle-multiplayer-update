package.path = "./?.lua;../?.lua;" .. package.path
local Json = require("online_json")

local encodedObject = Json.encode({})
assert(encodedObject == "{}")
local encodedArray = Json.encode(Json.array())
assert(encodedArray == "[]")
local value = {
    room = "AB\\nC123",
    ready = true,
    count = 4,
    empty = Json.null,
    players = Json.array({ "host", "guest" }),
}
local encoded = Json.encode(value)
local decoded, err = Json.decode(encoded)
assert(decoded, err)
assert(decoded.room == "AB\\nC123")
assert(decoded.ready == true and decoded.count == 4)
assert(decoded.empty == Json.null)
assert(decoded.players[1] == "host" and decoded.players[2] == "guest")
assert(Json.encode(decoded.players) == '["host","guest"]')

local unicode = assert(Json.decode('"\\uD83D\\uDE80"'))
assert(#unicode == 4)
assert(assert(Json.decode("0")) == 0)
assert(assert(Json.decode("-12.5e+2")) == -1250)
for _, invalid in ipairs({ "01", "1.", "1e", "[1,]", '{"a":}', "true false", '"bad\\q"' }) do
    assert(Json.decode(invalid) == nil, "accepted invalid JSON: " .. invalid)
end
print("online_json_spec: ok")

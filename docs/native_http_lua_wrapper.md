# Android native HTTP Lua wrapper

`native_http_c` is the low-level Lua C module. Its `start` accepts a JSON
string and its `poll` returns a JSON array string. The room/HTTP queue uses
Lua tables, so load `native_http.lua` as the conversion boundary:

```lua
local cModule = require("native_http_c")
local NativeHttp = require("native_http")
local jsonCodec = require("your_vendored_json_module")
local native = NativeHttp.new(cModule, jsonCodec)
local Driver = require("online_native_http_driver")
local driver = Driver.new(native)
```

The codec contract is deliberately small: `encode(value) -> string` and
`decode(string) -> Lua value`. Supply the JSON codec already used by the
game/package; this repository does not silently assume that LÖVE ships a
JSON module. GET requests encode an empty object when no body is supplied.

The wrapper validates the native response as an event array and validates
each event ID before exposing it to the async HTTP queue. It does not perform
network I/O itself.

## Verification boundary

The wrapper has a fake-native unit test. It has not been compiled into the
LÖVE Android module and does not establish that JNI, Java HTTPS, or Android
packaging works on a device. A real game bootstrap must provide a JSON codec
and load this wrapper only on Android; other platforms need their own native
driver or must report the transport as unavailable.

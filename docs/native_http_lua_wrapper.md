# Android native HTTP Lua stack

The Android transport stack is composed of:

- `native/android/native_http.cpp`: JNI/Lua C module exported as `native_http_c`.
- `native/android/src/java/org/love2d/nativehttp/NativeHttp.java`: bounded asynchronous HTTPS worker.
- `native_http.lua`: JSON-string/table adapter.
- `online_json.lua`: self-contained JSON codec used by the adapter.
- `online_android_http.lua`: Android bootstrap returning the dot-call driver
  expected by `online_http_queue.lua`.

The bootstrap is loaded only by Android-specific game initialization:

```lua
local httpDriver = require("online_android_http").new()
local room = require("online_room_async").new(SIGNALING_BASE_URL, httpDriver, peerTransport)
```

Do not load this bootstrap on desktop or unsupported platforms. Those builds
must provide their own native HTTP driver or report online mode unavailable.

The native worker accepts HTTPS only, retains platform TLS verification,
disables redirects, bounds request and response sizes, limits in-flight work,
and returns completion events for Lua-thread polling. It does not invoke Lua
from worker threads.

## Verification boundary

GitHub Actions covers JSON codec, wrapper, adapter, queue, and async room
unit tests. It does not compile the JNI/C++ or Java sources. No LÖVE 11.5
Android build, APK, emulator run, or physical-device test has yet verified
the native transport.

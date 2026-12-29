# Native HTTPS Lua adapter contract

## Lua boundary

`online_native_http_driver.lua` adapts a platform module to
`online_http_queue.lua`. The Android implementation is provided by
`native/android`, `native_http.lua`, `online_json.lua`, and
`online_android_http.lua`.

The driver contract is:

- `start(id, method, absoluteHttpsUrl, bodyTableOrNil) -> true | false, reason`
- `poll() -> event[]`
- `cancel(id) -> boolean`
- `close() -> nil`

A completion event is `{ id = 1, status = 200, payload = { ... } }` or
`{ id = 1, status = 0, error = "network_error" }`.

## Android implementation

The Java worker runs HTTPS operations away from the LÖVE thread. It requires
HTTPS, uses Android's default TLS certificate/hostname verification, disables
redirects, bounds request/response bodies and outstanding operations, and
publishes JSON completion records for Lua-thread polling. The C++ JNI bridge
resolves the helper through the active Activity class loader. The JSON codec
and Lua wrapper convert between the native JSON-string API and the queue's
table API.

## Verification status

The Lua codec/wrapper/driver/queue tests run in GitHub Actions. The Android
Java and C++ sources have not yet been compiled against a pinned LÖVE 11.5
tree or verified in an APK/device. Do not treat the native bridge as
production-ready until that build and runtime validation passes.

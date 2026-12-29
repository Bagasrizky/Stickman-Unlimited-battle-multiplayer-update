# Native HTTPS Lua adapter contract

## Lua boundary

`online_native_http_driver.lua` adapts the platform module to the `online_http_queue.lua` driver interface. The native module is supplied by platform bootstrap; this adapter does not load arbitrary binaries or perform network I/O.

The native module must expose:

- `start(id, method, absoluteHttpsUrl, bodyTableOrNil) -> true | false, reason`
- `poll() -> event[]`
- `cancel(id) -> boolean`
- `close() -> nil`

A completion event is `{ id = 1, status = 200, payload = { decodedJson = true } }` or `{ id = 1, status = 0, error = "network_error" }`.

## Native implementation requirements

1. `start` only validates, copies, and enqueues the request, then returns promptly. DNS, TLS, upload, download, and JSON parsing must not block the LÖVE thread.
2. Accept HTTPS only. Verify TLS certificates and hostnames; never disable certificate validation.
3. Serialize request bodies as JSON and decode response JSON into a Lua-compatible table before publishing completion events.
4. Bound request body, response body, header, and queued-event sizes. Reject oversized responses before unbounded allocation.
5. `poll` drains a bounded batch of completed events and never waits for network activity.
6. `cancel` is safe for unknown/already-completed IDs. `close` cancels outstanding work and stops native workers without calling Lua from worker threads.
7. Native worker threads own buffers until completion has been copied into the event queue. No Lua API calls from worker threads.

## Status

The Lua adapter and fake-native contract tests are implemented. No native Android or desktop HTTPS module is present yet. This adapter alone cannot contact the signaling Worker. `online_signaling.lua` and `online_room.lua` remain synchronous and have not been migrated to async state machines; no game integration has occurred.

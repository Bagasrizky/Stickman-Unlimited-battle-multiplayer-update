# Android HTTPS transport implementation design

## Decision

For the Android build, use a Java-side asynchronous HTTPS executor exposed to Lua through a small native Lua C module. Do not use blocking `lua-https` calls on the LÖVE frame thread, and do not add an unverified libcurl binary or assume it is available in the Android NDK.

This is an Android-specific implementation. Desktop will need a separate native transport that preserves the same Lua adapter contract.

The upstream LÖVE 11.5 `GameActivity` extends SDL's `SDLActivity`, and its source exposes the current activity through SDL's `mSingleton` pattern. The native bridge still needs a verified way to obtain the current thread's `JNIEnv` and resolve the app class from the correct class loader; it must not assume an arbitrary native worker thread can use `FindClass` for application classes.

## Android module layout

Target the verified LÖVE 11.5 third-party module layout:

```
love/src/jni/lua-modules/native_http/
  Android.mk
  java.txt
  src/
    native_http.cpp
    java/
      org/love2d/nativehttp/NativeHttp.java
```

The module is loaded as `require("native_http")`; its `LOCAL_MODULE_FILENAME` must be `native_http`, matching the directory name.

The C module is responsible for:
- Validating and copying Lua arguments on the Lua thread.
- Converting the JSON-compatible request body table to bounded JSON.
- Calling the Java helper to enqueue a request.
- Polling completed Java results on the Lua thread and converting decoded JSON objects into Lua tables.
- Exposing `start`, `poll`, `cancel`, and `close` with the exact dot-call API expected by `online_native_http_driver.lua`.

The Java helper is responsible for:
- A bounded `ExecutorService` and bounded completion queue.
- HTTPS-only URLs.
- `HttpsURLConnection` with platform-default certificate and hostname verification; no trust-all manager or permissive hostname verifier.
- Connect/read timeouts and bounded request/response sizes.
- JSON request/response handling.
- Cancellation and idempotent shutdown.
- Never invoking Lua or native Lua callbacks from worker threads.

## Threading and lifecycle

All JNI entry points are called from the LÖVE/Lua thread. Java workers own request buffers and publish immutable completion records into a concurrent queue. Lua's `poll()` drains only a bounded number of completed records. The helper must not retain pointers into Lua memory.

The module must handle:
- Request cancellation before start, during I/O, and after completion.
- Duplicate request IDs.
- Queue saturation and oversized bodies/responses.
- App pause/resume and process shutdown.
- A close racing with an in-flight worker.
- Malformed JSON and non-2xx HTTP responses.

The Java helper must not keep an Activity reference. JNI class lookup must use the application's class loader rather than assuming `FindClass` can resolve an application class from every native thread. Native callbacks must never be invoked from Java workers.

## Lua adapter compatibility

The public Lua driver contract remains:

- `driver.start(id, method, absoluteHttpsUrl, bodyTableOrNil)`
- `driver.poll() -> event[]`
- `driver.cancel(id)`
- `driver.close()`

Events use `{ id, status, payload }` on HTTP completion or `{ id, status = 0, error }` on transport failure. The native bridge must return decoded JSON payload tables, not raw strings, because the async signaling client consumes structured payloads.

## Security and resource limits

Initial conservative limits should be explicit constants and tested:
- At most 8 in-flight requests.
- Request JSON body at most 64 KiB.
- Response body at most 256 KiB.
- At most 32 completion events drained per poll.
- Finite connect and read timeouts.
- HTTPS only, with certificate-chain and hostname checks enabled.

Do not log authorization tokens, room credentials, or complete request/response bodies.

## Validation gates before integration

1. Compile the module against the exact LÖVE 11.5 Android tag and NDK version documented in `love_android_115_integration.md`.
2. Add native/Java unit or instrumentation coverage for HTTPS rejection, TLS verification, size limits, queue saturation, cancellation, malformed JSON, non-2xx responses, and shutdown races.
3. Run the real module through `online_native_http_driver.lua` and `online_http_queue.lua` on an Android device.
4. Verify the LÖVE frame loop remains responsive during slow DNS, TLS, and server responses.
5. Only then configure the signaling Worker URL and migrate the game facade.

## Status

A first Android Java worker implementation now exists at `native/android/src/java/org/love2d/nativehttp/NativeHttp.java`, with its source-root marker at `native/android/java.txt`. It provides bounded asynchronous HTTPS requests, a JSON completion queue, and cancellation suppression. It is not yet a working Lua native module: the JNI/Lua C bridge, `Android.mk`, JSON-to-Lua conversion, and integration into a pinned LÖVE 11.5 Android tree are still missing. No Android NDK build or device test has been performed. The new C++ bridge has not been compiled against the pinned LÖVE 11.5 tree. The Lua fake-driver tests do not prove native HTTPS functionality.


## JNI bridge milestone (source only)

The current bridge uses SDL2's `SDL_AndroidGetJNIEnv` and
`SDL_AndroidGetActivity`, then obtains the Activity's class loader and loads
`org.love2d.nativehttp.NativeHttp`. This avoids relying on `FindClass` for an
application class. The module is named `native_http` to match the LÖVE 11.5
third-party module folder-name requirement and uses LuaJIT 5.1's
`luaL_register` entry point.

The bridge's low-level API accepts a JSON string for the body and returns the
completion queue as a JSON string. A Lua wrapper must still encode request
tables and decode completion events before it can be passed to
`online_native_http_driver.lua`. No compilation or runtime verification has
been performed.

# Android native HTTPS worker

This directory contains the Android-side asynchronous HTTPS worker for the planned LÖVE 11.5 `native_http` module.

- Java source: `src/java/org/love2d/nativehttp/NativeHttp.java`
- LÖVE module Java source path: copy this directory's `java.txt` into the module root; it points to `src/java`.
- The Java helper is not yet callable from Lua. The JNI/Lua C module, Android.mk, JSON-to-Lua conversion, and build integration remain to be implemented.
- No Android compilation or device test has been performed.

The helper uses platform-default HTTPS certificate and hostname verification, rejects non-HTTPS URLs, bounds worker concurrency and response sizes, and queues completion JSON for polling on the Lua thread. It does not invoke Lua from worker threads.

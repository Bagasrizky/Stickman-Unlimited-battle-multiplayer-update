# LÖVE 11.5 Android native-module integration notes

## Confirmed upstream layout

The upstream `love2d/love-android` tag `11.5` contains the third-party Lua C module directory:

`love/src/jni/lua-modules/`

Its `lua-modules-readme.txt` specifies:

- One subdirectory per native Lua module.
- An `Android.mk` file in each module directory.
- `LOCAL_MODULE_FILENAME` must match the module folder name.
- Lua headers and symbols are linked through `liblove`.
- A module that needs Java-side sources must provide `java.txt` containing the Java source root.

The parent `Android.mk` includes module subdirectories. This is the LÖVE 11.5 path; do not copy newer branch paths into this build without checking them.

## Upstream build toolchain

The upstream 11.5 tag README specifies:

- LuaJIT source and headers are in `love/src/jni/LuaJIT-2.1/src` (a sibling of the `love` submodule, not inside it).
- JDK 17.
- Android SDK API 34.
- Android NDK 25.2.9519653.
- Gradle task `assembleEmbedNoRecordRelease` for a fused game APK.

The project must be cloned with submodules. The original game source ZIP does not contain this Android project.

## Native HTTP implementation gate

A candidate implementation now exists in `native/android`: Java asynchronous HTTPS worker, JNI/Lua C module `native_http_c`, JSON codec, Lua wrapper, and Android bootstrap. The Lua modules are covered by CI; the C++/Java code has not yet been compiled against the exact LÖVE 11.5 tree. The implementation must not call Lua from worker threads, and the Lua-facing `start` and `poll` operations must remain non-blocking.

Before choosing a backend, the implementation must demonstrate all of the following in a real LÖVE 11.5 Android build:

1. HTTPS certificate and hostname verification remain enabled.
2. Request bodies and responses are bounded.
3. Multiple requests can be in flight.
4. Completion events are delivered only when Lua polls on the main thread.
5. Cancellation and app shutdown do not leave worker threads or callbacks accessing freed state.
6. The adapter contract tests pass against the real native module, not only a fake.

A blocking `lua-https` request call is not sufficient for the current game loop. The existing Lua async queue must not be connected to a transport that blocks.

## Current status

The candidate Android HTTPS module source and packaging notes are present, but no pinned LÖVE 11.5 source tree, NDK build, custom APK, emulator run, or device test has been produced. The bridge must not be described as verified until those steps pass. The Multiplayer menu remains locked and the original LAN/gameplay files remain untouched.

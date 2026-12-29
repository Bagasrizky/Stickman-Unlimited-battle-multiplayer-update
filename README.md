# Stickman Unlimited Battle — Online Multiplayer Work

## Preservation boundary
The original LAN transport in `network.lua` remains separate and must not be repurposed. Online mode must use a distinct mode value and must not alter existing gameplay, menus, settings, assets, or LAN behavior except for the smallest explicit menu/game hooks required later.

## Online architecture
- Manual-signaling lobby: host p1 plus up to three assigned client slots p2-p4; no short room code or rendezvous service.
- No dedicated game server, Cloudflare Worker, VPN, ZeroTier, Tailscale, Meshnet, TURN, or gameplay relay.
- WebRTC DataChannels carry gameplay directly between devices.
- Signaling uses manual copy/paste offer/answer/ICE text bundles through an ordinary messaging app; a short room code alone cannot connect peers without a rendezvous service.
- STUN is optional address discovery (not a gameplay relay); disable it for a literal no-external-service mode, with substantially lower internet connectivity.
- Host-authoritative match simulation; host departure closes the room, with no host migration.

## Implemented source modules in this repository
- `online.lua`: isolated online facade and lifecycle interface.
- `online_signaling.lua`: HTTPS signaling client with injected HTTP transport.
- `online_http_queue.lua`: asynchronous request/completion queue; native driver work is started without blocking and Lua callbacks are dispatched from the main-thread update.
- `online_native_http_driver.lua`: strict adapter for the platform-native HTTPS module.
- `online_json.lua`: self-contained JSON codec for the Android native bridge.
- `online_android_http.lua`: Android bootstrap joining the JNI module, Lua wrapper, and asynchronous HTTP driver.
- `online_webrtc.lua`: Lua adapter for host-star WebRTC DataChannels.
- `online_game_session.lua`: host-authoritative input validation and snapshot exchange adapter, designed to connect through minimal callbacks to the existing game simulation.
- `native/webrtc/webrtc_native.cpp`: libdatachannel C API binding; the Linux x86_64 module compiles, loads, and passes a two-peer loopback DataChannel test in CI. Android arm64 build automation has been added and is a separate in-progress gate.
- `native/android/`: candidate Java/JNI HTTPS implementation with bounded asynchronous requests and TLS verification.
- `online_signaling_async.lua`: callback-based signaling client using the HTTP completion queue; the original synchronous signaling client remains available and unchanged.
- `online_room_async.lua`: asynchronous room/lobby orchestration kept separate from the legacy room module and LAN code.
- `online_room.lua`: room orchestration, player/readiness refresh, signal dispatch, host start gate, and DataChannel send delegation.
- `server/src/worker.js`: signaling-only room service.
- `docs/`: integration boundaries, adapter contracts, the verified libdatachannel C API mapping (`docs/native_webrtc_c_api_mapping.md`), the confirmed LÖVE 11.5 Android module packaging path (`docs/love_android_115_integration.md`), and the Android asynchronous HTTPS transport design (`docs/android_https_transport_design.md`).


- `online_bootstrap.lua`: legacy HTTPS/Worker composition root, not used by the serverless P2P path.
- `online_p2p_bootstrap.lua`: direct WebRTC bootstrap with no HTTP/signaling backend; defaults to no STUN server.
- `online_game_binding.lua`: callback-based host-authoritative session binding; the original game supplies its frame/input callbacks without coupling this module to LAN.
- `docs/async_online_bootstrap.md`: runtime bootstrap contract.
- `docs/original_game_online_binding.md`: exact callback and preservation contract for the original LÖVE game.

## Not yet implemented / not yet playable
- The original game ZIP and assets are still maintained separately; the re-uploaded original archive has now been inspected and documented in `docs/uploaded_source_audit.md`.
- The native WebRTC binding is compiled and loopback-tested for Linux x86_64 in CI; Android arm64 compilation/packaging and Android device runtime validation remain pending.
- The legacy Worker signaling path is not part of the serverless design.
- The stage-2 host/join/connect/lobby route is integrated in the assembled `.love` package; see `docs/original_game_online_lobby_integration.md`. The original game sources remain packaged separately rather than stored as top-level repository files.
- The host-authoritative session layer is implemented and unit-tested, but it is not yet connected to the original game simulation. No APK or playable multiplayer build exists yet.

## Validation
GitHub Actions has separate regression suites for the signaling Worker and Lua online modules (protocol, signaling client, and room orchestration). The Lua suite covering protocol, signaling client, room orchestration, and facade passed in GitHub Actions runs `52436630599`, `52436642908`, and `52436650885`. These tests do not validate the native WebRTC bridge or game integration. The original LAN implementation must remain unchanged and be regression-tested after integration.

## Original source audit
See `docs/uploaded_source_audit.md` for confirmed integration points and the preservation boundary based on the re-uploaded original source. In particular, `network.lua` is excluded from planned changes.

## Required next integration stages
1. Build and validate the candidate native WebRTC binding against the pinned libdatachannel dependency; see `docs/native_webrtc_c_api_mapping.md` and `docs/libdatachannel_dependency.md`.
2. Add a separate `config.mode == "online"` gameplay path in `main.lua` and synchronize authoritative game state over DataChannels.
3. Complete snapshot application, connection timeouts, reconnect/leave handling, and packet-size tests.
4. Build and test Android and desktop artifacts, then verify LAN still works.


## Android HTTPS bridge milestone

A candidate JNI/Lua C + Java HTTPS transport now exists under `native/android`.
The native module is named `native_http_c` to avoid colliding with the Lua
`native_http.lua` wrapper. `online_json.lua` supplies the JSON codec and
`online_android_http.lua` constructs the asynchronous driver. Lua tests pass
in GitHub Actions (including the JSON codec and wrapper/driver integration).
The Java/C++ sources have not been compiled against the exact LÖVE 11.5 Android
tree or tested in an APK/device; this is not yet a verified runtime transport.


## Serverless manual signaling milestone

online_manual_signaling.lua implements a bounded, versioned copy/paste envelope for WebRTC offer/answer/ICE messages. See docs/serverless_manual_p2p.md for the connection flow and unavoidable NAT limitations. This module is not yet wired to the menu or native bridge; no playable multiplayer build is claimed.
\n\n## Stage-2 menu/lobby integration\n\nThe assembled stage-2 `.love` package contains the original game's separate serverless Multiplayer host/join/connect/lobby screens. Lua syntax, mocked P2P/manual-signaling tests, package integrity, and byte-for-byte LAN preservation checks passed. Actual device-to-device WebRTC remains unverified until `webrtc_native` is compiled and packaged. See `docs/original_game_online_lobby_integration.md`.\n

## Stage-3 gameplay integration

The stage-3 `.love` package now contains a distinct host-authoritative `online` simulation path and render-only `online_client` path. Clients send movement/skill/action inputs; the host runs the original simulation and sends frame snapshots with map metadata. `network.lua` remains byte-identical. Lua syntax and archive integrity checks passed. The native WebRTC module now compiles and passes a two-peer loopback test on Linux; Android arm64 compilation and device runtime are separate pending gates. See `docs/stage3_host_authoritative_gameplay.md`.


## Stage-4 native build scaffold

Added `native/webrtc/CMakeLists.txt`, `native/webrtc/build.sh`, `native/webrtc/BUILDING.md`, and `tests/native_module_smoke.lua` to define the LuaJIT/libdatachannel module build and its first smoke-test gate. Linux native compilation and two-peer loopback testing are now verified by GitHub Actions. The Android arm64 build workflow is added but remains a separate CI gate; no Android APK or playable online build is claimed until it passes and two-device testing succeeds. See `docs/stage4_native_build_scaffold.md` for exact validation status and remaining acceptance tests.

# Pinned WebRTC dependency

## Selected upstream release

- Project: `paullouisageneau/libdatachannel`
- Release tag: `v0.25.0`
- Annotated tag object: `7652c88145fa41d23f41acbc8d0ae8916256e34a`
- Resolved source commit: `af4d275e6a61ba3da7ed83dec8d2edb63f51a2bc`
- License: Mozilla Public License 2.0 (retain its license and notices when distributing source/binaries).

The source tag's submodule gitlinks resolve to:

| Dependency | Commit |
|---|---|
| nlohmann/json | `55f93686c01528224f448c19128836e7df245f72` |
| libjuice | `9924b454794e00237192c799b7d07d9c7b00af2e` |
| libsrtp | `d33b8ffb1491a0b4b58a206889f09800cf7310ab` |
| plog | `94899e0b926ac1b0f4750bfbd495167b4a6ae9ef` |
| usrsctp | `6a768c4618ca2442cfda21064075f84ff94c1863` |

## Initial build profile

For this game, only WebRTC data channels are needed. The initial native
build should disable media, WebSocket, examples, and tests, and use the C
API from `include/rtc/rtc.h`. It must be built separately for each Android
ABI using the same pinned source and dependency revisions. Do not use a
floating branch or an unpinned latest archive.

The bridge must configure only public STUN URIs in `rtcConfiguration`.
Do not set relay policy, TURN URIs, or proxy server. Use ordered/reliable
DataChannels initially.

## Integration gates

This pin is a source-selection decision, not proof of a successful Android
build. Before wiring it into the game, the project still needs:

1. Reproducible Android toolchain configuration for the selected ABIs.
2. A native Lua module that owns peer connections, maps peer IDs to handles,
   queues callbacks for Lua-thread polling, and bounds incoming message size.
3. A standalone native smoke test for offer/answer, trickled ICE, DataChannel
   open, message exchange, and cleanup.
4. A LÖVE 11.5 APK build and device validation.
5. The same native bridge built and validated for any desktop platform claimed.

No gameplay data may pass through the signaling Worker. If direct STUN-only
connectivity fails, return an explicit connection error; never fall back to a
relay, VPN, LAN alias, or external networking application.

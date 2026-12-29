# Android two-device P2P smoke test

The Android workflow builds a signed debug APK containing the isolated WebRTC smoke app and the ARM64 native module. It is a transport test harness, not the Stickman game APK and not gameplay integration.

## Install

1. Download the `stickman-p2p-android-arm64-debug.apk` artifact from the successful **Native WebRTC Android ARM64 build** GitHub Actions run.
2. Install it on both Android phones. The build targets `arm64-v8a`.
3. Connect the phones to the internet. STUN is used only for public-address discovery; game data is never relayed. No TURN, Worker, VPN, or game server is used.

## Connect

1. On phone A, open the test app and choose **BUAT HOST (p1)**.
2. On phone B, open the test app and choose **GABUNG CLIENT (p2)**.
3. On phone A, tap **EKSPOR & SALIN SINYAL** and send the copied text to phone B using any ordinary messaging app.
4. On phone B, paste the received text into the signal box and tap **IMPOR SINYAL**. Then tap **EKSPOR & SALIN SINYAL** and send the response text back to phone A.
5. On phone A, paste the response and tap **IMPOR SINYAL**.
6. Repeat export/import on both phones to exchange later ICE candidates. The app reports **DataChannel: OPEN** when a direct connection is established.
7. Once open, tap **KIRIM PESAN TES** on either phone. The other phone should display the received message.

## Interpreting failures

- If the native module cannot load, the Android package or LÖVE module ABI is incorrect.
- If signaling imports but the DataChannel never opens, the network may block direct P2P/UDP or STUN. STUN-only WebRTC cannot traverse every CGNAT or restrictive firewall. There is intentionally no TURN fallback.
- A successful smoke test proves direct transport between these two devices. It does not mean the original game's gameplay simulation is synchronized online.

The original singleplayer and LAN source files are not changed by this smoke app.

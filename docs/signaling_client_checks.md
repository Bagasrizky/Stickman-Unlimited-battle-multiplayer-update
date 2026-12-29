# Signaling client acceptance checklist

The Lua signaling client is intentionally transport-injected. The Android/desktop host supplies an HTTPS + JSON transport; this module never opens sockets itself.

## Required checks

1. Creating a room stores the returned six-character code, player ID, and private token.
2. Joining accepts lowercase input by normalizing it to uppercase, then rejects any code not exactly six alphanumeric characters.
3. Room state uses GET `/rooms/{code}`.
4. Ready state uses POST `/rooms/{code}/ready` and requires a boolean.
5. Only `offer`, `answer`, and `ice` messages may be sent through POST `/rooms/{code}/signal`.
6. Polling uses POST `/rooms/{code}/poll` and returns only the server's message array.
7. Leaving uses POST `/rooms/{code}/leave` and clears local credentials even when the request fails.
8. HTTP failures, malformed JSON responses, missing credentials, invalid target IDs, and invalid response shapes return errors without crashing.
9. No function in this module sends match state, player movement, attacks, weapons, or other gameplay packets.
10. Existing `network.lua` and LAN behavior remain untouched.

## Integration status

This module is not wired into the original menu yet. It requires an HTTPS/JSON transport supported by the target LÖVE Android and desktop builds. LÖVE 11.5 does not itself provide this Lua HTTP API by default; the platform package must supply it.

import test from "node:test";
import assert from "node:assert/strict";
import Worker, { Room } from "../src/worker.js";

function makeRoom() {
  const values = new Map();
  const storage = {
    get: async key => values.get(key),
    put: async (key, value) => values.set(key, structuredClone(value)),
    delete: async key => values.delete(key)
  };
  return new Room({ storage });
}
const post = (room, path, body) => room.fetch(new Request("https://room" + path, {
  method: "POST",
  headers: { "content-type": "application/json" },
  body: JSON.stringify(body)
}));
const json = async response => ({ status: response.status, body: await response.json() });

test("creates room with supplied six-character code", async () => {
  const room = makeRoom();
  const result = await json(await post(room, "/create", { code: "AB23CD" }));
  assert.equal(result.status, 201);
  assert.equal(result.body.code, "AB23CD");
  assert.equal(result.body.playerId, "p1");
  assert.ok(result.body.token);
});

test("rejects invalid room codes", async () => {
  const room = makeRoom();
  const result = await json(await post(room, "/create", { code: "bad" }));
  assert.equal(result.status, 400);
});

test("supports join, ready state, and all-ready calculation", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const guest = (await json(await post(room, "/join", {}))).body;
  assert.equal(guest.playerId, "p2");

  const ready = await json(await post(room, "/ready", { token: guest.token, ready: true }));
  assert.equal(ready.body.allReady, true);
  const state = await json(await room.fetch(new Request("https://room/state")));
  assert.equal(state.body.playerCount, 2);
  assert.equal(state.body.allReady, true);
  assert.equal(state.body.players.find(p => p.id === host.playerId).host, true);
  assert.equal(state.body.players.find(p => p.id === guest.playerId).host, false);
});

test("signals are private to their target and require authentication", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const guest = (await json(await post(room, "/join", {}))).body;

  const sent = await json(await post(room, "/signal", {
    token: host.token, to: guest.playerId, type: "offer", payload: { sdp: "test" }
  }));
  assert.equal(sent.body.accepted, true);
  const received = await json(await post(room, "/poll", { token: guest.token }));
  assert.equal(received.body.messages.length, 1);
  assert.equal(received.body.messages[0].from, host.playerId);

  const denied = await json(await post(room, "/poll", { token: "wrong" }));
  assert.equal(denied.status, 401);
});

test("rejects oversized signaling payloads", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const guest = (await json(await post(room, "/join", {}))).body;
  const result = await json(await post(room, "/signal", {
    token: host.token, to: guest.playerId, type: "offer", payload: { data: "x".repeat(13_000) }
  }));
  assert.equal(result.status, 413);
});

test("host leaving closes the room", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const left = await json(await post(room, "/leave", { token: host.token }));
  assert.equal(left.body.closed, true);
  const state = await json(await room.fetch(new Request("https://room/state")));
  assert.equal(state.status, 410);
});

test("enforces the four-player room limit", async () => {
  const room = makeRoom();
  await post(room, "/create", { code: "AB23CD" });
  const guests = [];
  for (let i = 0; i < 3; i++) guests.push(await json(await post(room, "/join", {})));
  assert.deepEqual(guests.map(x => x.status), [201, 201, 201]);
  const fifth = await json(await post(room, "/join", {}));
  assert.equal(fifth.status, 409);
  assert.equal(fifth.body.error, "room_full");
});

test("a guest leaving removes only that guest and their queued signals", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const guest = (await json(await post(room, "/join", {}))).body;
  await post(room, "/signal", {
    token: host.token, to: guest.playerId, type: "offer", payload: { sdp: "pending" }
  });
  const left = await json(await post(room, "/leave", { token: guest.token }));
  assert.equal(left.body.left, true);
  const state = await json(await room.fetch(new Request("https://room/state")));
  assert.deepEqual(state.body.players.map(p => p.id), [host.playerId]);
  const stale = await json(await post(room, "/poll", { token: host.token }));
  assert.equal(stale.body.messages.length, 0);
});

test("rejects unsupported signal types and unknown peers", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const guest = (await json(await post(room, "/join", {}))).body;
  const unsupported = await json(await post(room, "/signal", {
    token: host.token, to: guest.playerId, type: "gameplay", payload: { input: 1 }
  }));
  assert.equal(unsupported.status, 400);
  const unknown = await json(await post(room, "/signal", {
    token: host.token, to: "p99", type: "offer", payload: { sdp: "x" }
  }));
  assert.equal(unknown.status, 404);
});

test("bounds the signaling queue", async () => {
  const room = makeRoom();
  const host = (await json(await post(room, "/create", { code: "AB23CD" }))).body;
  const guest = (await json(await post(room, "/join", {}))).body;
  for (let i = 0; i < 128; i++) {
    const accepted = await json(await post(room, "/signal", {
      token: host.token, to: guest.playerId, type: "ice", payload: { candidate: String(i) }
    }));
    assert.equal(accepted.status, 200);
  }
  const overflow = await json(await post(room, "/signal", {
    token: host.token, to: guest.playerId, type: "ice", payload: { candidate: "overflow" }
  }));
  assert.equal(overflow.status, 429);
  assert.equal(overflow.body.error, "signal_queue_full");
});


test("public Worker routes create, join, state, and authenticated ready", async () => {
  const rooms = new Map();
  const env = {
    ROOMS: {
      idFromName: name => name,
      get: id => {
        if (!rooms.has(id)) rooms.set(id, makeRoom());
        const room = rooms.get(id);
        return { fetch: (input, init) => room.fetch(input instanceof Request ? input : new Request(input, init)) };
      }
    }
  };
  const call = (method, path, body) => Worker.fetch(new Request("https://signal.example" + path, {
    method,
    headers: body === undefined ? {} : { "content-type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body)
  }), env);

  const created = await json(await call("POST", "/rooms", {}));
  assert.equal(created.status, 201);
  assert.match(created.body.code, /^[A-Z0-9]{6}$/);
  const code = created.body.code;
  const joined = await json(await call("POST", "/rooms/" + code + "/join", {}));
  assert.equal(joined.status, 201);
  const ready = await json(await call("POST", "/rooms/" + code + "/ready", {
    token: joined.body.token, ready: true
  }));
  assert.equal(ready.status, 200);
  assert.equal(ready.body.allReady, true);
  const state = await json(await call("GET", "/rooms/" + code));
  assert.equal(state.status, 200);
  assert.equal(state.body.players.length, 2);
  assert.equal(state.body.players.find(p => p.id === created.body.playerId).host, true);
});

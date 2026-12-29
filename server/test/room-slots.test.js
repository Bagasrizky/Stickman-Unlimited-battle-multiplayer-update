import test from "node:test";
import assert from "node:assert/strict";
import { Room } from "../src/worker.js";

function makeRoom() {
  const values = new Map();
  const state = {
    storage: {
      async get(key) { return values.get(key); },
      async put(key, value) { values.set(key, structuredClone(value)); },
      async delete(key) { values.delete(key); }
    }
  };
  return new Room(state);
}

async function request(room, path, body) {
  const response = await room.fetch(new Request("https://room" + path, {
    method: body === undefined ? "GET" : "POST",
    headers: body === undefined ? {} : { "content-type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body)
  }));
  return { status: response.status, body: await response.json() };
}

test("room reuses supported p2-p4 IDs after a player leaves", async () => {
  const room = makeRoom();
  const created = await request(room, "/create", { code: "ABC234" });
  assert.equal(created.status, 201);
  const hostToken = created.body.token;

  const p2 = await request(room, "/join", {});
  const p3 = await request(room, "/join", {});
  assert.equal(p2.body.playerId, "p2");
  assert.equal(p3.body.playerId, "p3");

  const left = await request(room, "/leave", { token: p2.body.token });
  assert.equal(left.status, 200);

  const replacement = await request(room, "/join", {});
  assert.equal(replacement.status, 201);
  assert.equal(replacement.body.playerId, "p2");

  const state = await request(room, "/state");
  assert.deepEqual(state.body.players.map(player => player.id), ["p1", "p3", "p2"]);
  assert.equal(typeof hostToken, "string");
});

test("room never allocates an ID outside p1-p4", async () => {
  const room = makeRoom();
  await request(room, "/create", { code: "XYZ234" });
  const players = [];
  for (let i = 0; i < 3; i++) players.push(await request(room, "/join", {}));
  assert.deepEqual(players.map(x => x.body.playerId), ["p2", "p3", "p4"]);
  const full = await request(room, "/join", {});
  assert.equal(full.status, 409);
  assert.equal(full.body.error, "room_full");
});

/**
 * Signaling-only coordinator for Stickman Unlimited Battle.
 * It coordinates room membership and SDP/ICE messages; it never forwards gameplay.
 */
const ROOM_TTL_MS = 2 * 60 * 60 * 1000;
const MAX_SIGNAL_BYTES = 12 * 1024;
const MAX_QUEUED_SIGNALS = 128;
const reply = (value, status = 200) => new Response(JSON.stringify(value), {
  status,
  headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" }
});
const randomHex = (n = 24) => Array.from(crypto.getRandomValues(new Uint8Array(n)),
  b => b.toString(16).padStart(2, "0")).join("");
const roomCode = () => {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return Array.from(crypto.getRandomValues(new Uint8Array(6)), b => chars[b % chars.length]).join("");
};
const publicPlayers = room => room.players.map(({ id, ready }) => ({ id, ready, host: id === room.host }));

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "POST" && url.pathname === "/rooms") {
      const code = roomCode();
      const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
      const result = await stub.fetch("https://room/create", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ code })
      });
      return new Response(result.body, { status: result.status, headers: result.headers });
    }
    const match = url.pathname.match(/^\/rooms\/([A-Z0-9]{6})(?:\/(join|ready|signal|poll|leave))?$/);
    if (!match) return reply({ error: "not_found" }, 404);
    const stub = env.ROOMS.get(env.ROOMS.idFromName(match[1]));
    return stub.fetch(new Request("https://room/" + (match[2] || "state"), request));
  }
};

export class Room {
  constructor(state) { this.state = state; }

  async read() {
    const room = await this.state.storage.get("room");
    if (!room) return null;
    if (Date.now() - room.lastActivity > ROOM_TTL_MS) {
      await this.state.storage.delete("room");
      return null;
    }
    return room;
  }

  async write(room) {
    room.lastActivity = Date.now();
    await this.state.storage.put("room", room);
  }

  async fetch(request) {
    const path = new URL(request.url).pathname;

    if (request.method === "POST" && path === "/create") {
      if (await this.read()) return reply({ error: "room_exists" }, 409);
      let input;
      try { input = await request.json(); } catch { return reply({ error: "invalid_json" }, 400); }
      if (!input || typeof input.code !== "string" || !/^[A-Z0-9]{6}$/.test(input.code))
        return reply({ error: "invalid_room_code" }, 400);
      const token = randomHex();
      const room = {
        code: input.code,
        host: "p1",
        nextPlayer: 2,
        players: [{ id: "p1", auth: token, ready: true }],
        signals: [],
        created: Date.now(),
        lastActivity: Date.now()
      };
      await this.write(room);
      return reply({ code: room.code, playerId: "p1", token, maxPlayers: 4 }, 201);
    }

    const room = await this.read();
    if (!room) return reply({ error: "room_closed" }, 410);

    if (request.method === "GET" && path === "/state") {
      await this.write(room);
      const allReady = room.players.length >= 2 && room.players.every(p => p.ready);
      return reply({ code: room.code, players: publicPlayers(room), playerCount: room.players.length,
        maxPlayers: 4, allReady });
    }

    if (request.method !== "POST") return reply({ error: "method_not_allowed" }, 405);
    const length = Number(request.headers.get("content-length") || 0);
    if (length > 16 * 1024) return reply({ error: "request_too_large" }, 413);

    let body;
    try { body = await request.json(); } catch { return reply({ error: "invalid_json" }, 400); }
    if (!body || typeof body !== "object" || Array.isArray(body))
      return reply({ error: "invalid_body" }, 400);

    if (path === "/join") {
      if (room.players.length >= 4) return reply({ error: "room_full" }, 409);
      // Reuse the first free slot in the supported p1..p4 range.
      // A monotonically increasing counter could otherwise assign p5 after
      // someone leaves, while the Lua protocol only accepts player IDs 1..4.
      const occupied = new Set(room.players.map(player => player.id));
      let slot = null;
      for (let n = 2; n <= 4; n++) {
        const candidate = "p" + n;
        if (!occupied.has(candidate)) { slot = candidate; break; }
      }
      if (!slot) return reply({ error: "room_full" }, 409);
      const id = slot;
      const token = randomHex();
      room.players.push({ id, auth: token, ready: false });
      await this.write(room);
      return reply({ playerId: id, token, players: publicPlayers(room) }, 201);
    }

    if (typeof body.token !== "string") return reply({ error: "unauthorized" }, 401);
    const player = room.players.find(p => p.auth === body.token);
    if (!player) return reply({ error: "unauthorized" }, 401);

    if (path === "/ready") {
      if (typeof body.ready !== "boolean") return reply({ error: "invalid_ready_state" }, 400);
      player.ready = body.ready;
      await this.write(room);
      return reply({ players: publicPlayers(room),
        allReady: room.players.length >= 2 && room.players.every(p => p.ready) });
    }

    if (path === "/signal") {
      if (!["offer", "answer", "ice"].includes(body.type) ||
          typeof body.to !== "string" || body.to === player.id ||
          body.payload === undefined || body.payload === null)
        return reply({ error: "invalid_signal" }, 400);
      if (!room.players.some(p => p.id === body.to)) return reply({ error: "peer_not_found" }, 404);
      let payloadBytes;
      try { payloadBytes = new TextEncoder().encode(JSON.stringify(body.payload)).byteLength; }
      catch { return reply({ error: "invalid_signal_payload" }, 400); }
      if (payloadBytes > MAX_SIGNAL_BYTES) return reply({ error: "signal_too_large" }, 413);
      if (room.signals.length >= MAX_QUEUED_SIGNALS) return reply({ error: "signal_queue_full" }, 429);
      room.signals.push({ from: player.id, to: body.to, type: body.type, payload: body.payload, at: Date.now() });
      await this.write(room);
      return reply({ accepted: true });
    }

    if (path === "/poll") {
      const messages = room.signals.filter(s => s.to === player.id);
      room.signals = room.signals.filter(s => s.to !== player.id);
      await this.write(room);
      return reply({ messages });
    }

    if (path === "/leave") {
      if (player.id === room.host) {
        await this.state.storage.delete("room");
        return reply({ closed: true });
      }
      room.players = room.players.filter(p => p.id !== player.id);
      room.signals = room.signals.filter(s => s.from !== player.id && s.to !== player.id);
      await this.write(room);
      return reply({ left: true });
    }

    return reply({ error: "not_found" }, 404);
  }
}

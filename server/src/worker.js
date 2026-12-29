/**
 * Signaling-only coordinator for Stickman Unlimited Battle.
 * It coordinates room membership and SDP/ICE messages; it never forwards gameplay.
 */
const reply = (value, status = 200) => new Response(JSON.stringify(value), {
  status, headers: { "content-type": "application/json", "cache-control": "no-store" }
});
const randomHex = (n = 24) => Array.from(crypto.getRandomValues(new Uint8Array(n)),
  b => b.toString(16).padStart(2, "0")).join("");
const roomCode = () => {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return Array.from(crypto.getRandomValues(new Uint8Array(6)), b => chars[b % chars.length]).join("");
};

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "POST" && url.pathname === "/rooms") {
      const code = roomCode();
      const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
      const result = await stub.fetch("https://room/create", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ code }) });
      return new Response(result.body, { status: result.status, headers: result.headers });
    }
    const m = url.pathname.match(/^\/rooms\/([A-Z0-9]{6})(?:\/(join|ready|signal|poll|leave))?$/);
    if (!m) return reply({ error: "not_found" }, 404);
    const stub = env.ROOMS.get(env.ROOMS.idFromName(m[1]));
    return stub.fetch(new Request("https://room/" + (m[2] || "state"), request));
  }
};

export class Room {
  constructor(state) { this.state = state; }
  async read() { return await this.state.storage.get("room"); }
  async write(room) { await this.state.storage.put("room", room); }
  async fetch(request) {
    const path = new URL(request.url).pathname;
    if (request.method === "POST" && path === "/create") {
      if (await this.read()) return reply({ error: "room_exists" }, 409);
      const auth = randomHex();
      const room = { host: "p1", players: [{ id: "p1", auth, ready: false }], signals: [], created: Date.now() };
      await this.write(room);
      return reply({ code, playerId: "p1", token: auth, maxPlayers: 4 }, 201);
    }
    const room = await this.read();
    if (!room) return reply({ error: "room_closed" }, 410);
    if (request.method === "GET" && path === "/state")
      return reply({ players: room.players.map(({ id, ready }) => ({ id, ready })), maxPlayers: 4 });
    if (request.method !== "POST") return reply({ error: "method_not_allowed" }, 405);
    let body;
    try { body = await request.json(); } catch { return reply({ error: "invalid_json" }, 400); }
    if (path === "/join") {
      if (room.players.length >= 4) return reply({ error: "room_full" }, 409);
      const id = "p" + (room.players.length + 1), auth = randomHex();
      room.players.push({ id, auth, ready: false });
      await this.write(room);
      return reply({ playerId: id, token: auth, players: room.players.map(({ id, ready }) => ({ id, ready })) }, 201);
    }
    const player = room.players.find(p => p.auth === body.token);
    if (!player) return reply({ error: "unauthorized" }, 401);
    if (path === "/ready") {
      player.ready = !!body.ready;
      await this.write(room);
      return reply({ players: room.players.map(({ id, ready }) => ({ id, ready })) });
    }
    if (path === "/signal") {
      if (!["offer", "answer", "ice"].includes(body.type) ||
          typeof body.to !== "string" || body.payload == null)
        return reply({ error: "invalid_signal" }, 400);
      if (!room.players.some(p => p.id === body.to)) return reply({ error: "peer_not_found" }, 404);
      room.signals.push({ from: player.id, to: body.to, type: body.type, payload: body.payload, at: Date.now() });
      if (room.signals.length > 128) room.signals.splice(0, room.signals.length - 128);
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

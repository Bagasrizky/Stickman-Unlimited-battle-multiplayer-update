-- online_protocol.lua
-- Envelope dan validasi paket gameplay untuk koneksi WebRTC DataChannel.
-- Host-authoritative: client mengirim input, host mengirim snapshot.
-- Modul ini murni Lua dan tidak menyentuh network.lua (LAN).
local Protocol = {}

Protocol.VERSION = 1
Protocol.MAX_ACTIONS = 4
Protocol.ACTIONS = {
    throw = true, surrender = true,
    restart = true, select = true, home = true,
    yes = true, no = true,
    end_next = true, end_reselect = true, end_quit = true,
}

local function integer(value, minValue, maxValue)
    return type(value) == "number" and value == math.floor(value)
        and value >= minValue and value <= maxValue
end

local function finite(value)
    return type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function copyArray(source, limit)
    local result = {}
    for i = 1, math.min(#(source or {}), limit or #source) do
        result[i] = source[i]
    end
    return result
end

function Protocol.newSession(matchId, localPlayerId, role)
    assert(type(matchId) == "string" and #matchId >= 1 and #matchId <= 64,
        "matchId tidak valid")
    assert(integer(localPlayerId, 1, 4), "localPlayerId harus 1..4")
    assert(role == "host" or role == "client", "role tidak valid")
    return {
        matchId = matchId,
        localPlayerId = localPlayerId,
        role = role,
        sendSeq = 0,
        lastInputSeq = {},
        lastSnapshotSeq = 0,
    }
end

local function envelope(session, kind)
    session.sendSeq = session.sendSeq + 1
    return {
        version = Protocol.VERSION,
        matchId = session.matchId,
        type = kind,
        seq = session.sendSeq,
        sender = session.localPlayerId,
    }
end

function Protocol.makeInput(session, dx, dy, skill, actions)
    assert(session.role == "client", "hanya client mengirim input")
    assert(finite(dx) and finite(dy), "arah input harus angka finite")
    local packet = envelope(session, "input")
    packet.dx, packet.dy = clamp(dx, -1, 1), clamp(dy, -1, 1)
    packet.skill = skill == true
    packet.actions = {}
    for i, action in ipairs(actions or {}) do
        if i > Protocol.MAX_ACTIONS then break end
        if Protocol.ACTIONS[action] then
            packet.actions[#packet.actions + 1] = action
        end
    end
    return packet
end

function Protocol.acceptInput(session, packet, authenticatedPlayerId)
    if session.role ~= "host" then return nil, "not_host" end
    if type(packet) ~= "table" or packet.version ~= Protocol.VERSION
        or packet.type ~= "input" or packet.matchId ~= session.matchId then
        return nil, "invalid_input_packet"
    end
    if not integer(authenticatedPlayerId, 1, 4)
        or packet.sender ~= authenticatedPlayerId
        or authenticatedPlayerId == session.localPlayerId then
        return nil, "sender_mismatch"
    end
    if not integer(packet.seq, 1, 2147483647) then return nil, "invalid_sequence" end
    local previous = session.lastInputSeq[authenticatedPlayerId] or 0
    if packet.seq <= previous then return nil, "stale_input" end
    if not finite(packet.dx) or not finite(packet.dy)
        or packet.dx < -1 or packet.dx > 1 or packet.dy < -1 or packet.dy > 1
        or type(packet.skill) ~= "boolean" or type(packet.actions) ~= "table"
        or #packet.actions > Protocol.MAX_ACTIONS then
        return nil, "invalid_input_payload"
    end
    for _, action in ipairs(packet.actions) do
        if not Protocol.ACTIONS[action] then return nil, "invalid_action" end
    end
    session.lastInputSeq[authenticatedPlayerId] = packet.seq
    return {
        playerId = authenticatedPlayerId,
        dx = packet.dx, dy = packet.dy, skill = packet.skill,
        actions = copyArray(packet.actions, Protocol.MAX_ACTIONS),
    }
end

function Protocol.makeSnapshot(session, frame, tick)
    assert(session.role == "host", "hanya host mengirim snapshot")
    assert(type(frame) == "table", "frame snapshot wajib berupa table")
    assert(integer(tick, 0, 2147483647), "tick tidak valid")
    local packet = envelope(session, "snapshot")
    packet.tick = tick
    packet.frame = frame
    return packet
end

function Protocol.acceptSnapshot(session, packet, authenticatedHostId)
    if session.role ~= "client" then return nil, "not_client" end
    if type(packet) ~= "table" or packet.version ~= Protocol.VERSION
        or packet.type ~= "snapshot" or packet.matchId ~= session.matchId then
        return nil, "invalid_snapshot_packet"
    end
    if not integer(authenticatedHostId, 1, 4)
        or packet.sender ~= authenticatedHostId or authenticatedHostId == session.localPlayerId then
        return nil, "sender_mismatch"
    end
    if not integer(packet.seq, 1, 2147483647)
        or packet.seq <= session.lastSnapshotSeq then return nil, "stale_snapshot" end
    if not integer(packet.tick, 0, 2147483647) or type(packet.frame) ~= "table"
        or type(packet.frame.players) ~= "table" then
        return nil, "invalid_snapshot_payload"
    end
    session.lastSnapshotSeq = packet.seq
    return packet.frame, packet.tick
end

return Protocol

-- online_manual_signaling.lua
-- Out-of-band WebRTC signaling: copy/paste JSON between players.
-- No room server, Cloudflare Worker, VPN app, TURN relay, or gameplay relay.
-- Native WebRTC must emit offer/answer/ICE via setSignalHandler and
-- accept them via onSignal(peerId, kind, payload).
local Json = require("online_json")

local Manual = {}
Manual.__index = Manual
local VALID = { offer = true, answer = true, ice = true }
local function validPlayerId(id) return type(id) == "string" and id:match("^p[1-4]$") ~= nil end
local function validPayload(kind, payload)
    if type(payload) ~= "table" then return false end
    if kind == "offer" or kind == "answer" then
        return type(payload.sdp) == "string" and #payload.sdp > 0 and #payload.sdp <= 196608
    end
    return type(payload.candidate) == "string" and #payload.candidate > 0
        and #payload.candidate <= 8192
        and (payload.mid == nil or type(payload.mid) == "string")
end

function Manual.new(peerAdapter, localPlayerId)
    assert(type(peerAdapter) == "table", "peer_adapter_required")
    assert(type(peerAdapter.setSignalHandler) == "function", "signal_handler_unavailable")
    assert(type(peerAdapter.onSignal) == "function", "signal_import_unavailable")
    assert(type(localPlayerId) == "string" and localPlayerId:match("^p[1-4]$"), "invalid_local_player_id")
    local self = setmetatable({ peer = peerAdapter, localPlayerId = localPlayerId, pending = {}, closed = false }, Manual)
    peerAdapter.setSignalHandler(function(peerId, kind, payload)
        if self.closed or not validPlayerId(peerId) or peerId == self.localPlayerId
            or not VALID[kind] or not validPayload(kind, payload) then return false, "invalid_local_signal" end
        if #self.pending >= 128 then return false, "signal_queue_full" end
        self.pending[#self.pending + 1] = { to = peerId, kind = kind, payload = payload }
        return true
    end)
    return self
end

function Manual:exportFor(peerId)
    if self.closed then return nil, "transport_closed" end
    if not validPlayerId(peerId) or peerId == self.localPlayerId then return nil, "invalid_peer_id" end
    local signals, keep = {}, {}
    for _, signal in ipairs(self.pending) do
        if signal.to == peerId then signals[#signals + 1] = { kind = signal.kind, payload = signal.payload }
        else keep[#keep + 1] = signal end
    end
    if #signals == 0 then return nil, 'no_pending_signals' end
    local ok, encoded = pcall(Json.encode, { protocol = 'stickman-p2p-manual', version = 1, from = self.localPlayerId, to = peerId, signals = signals })
    if not ok then return nil, 'signal_encode_failed' end
    self.pending = keep
    return encoded
end

function Manual:importFrom(text, expectedPeerId)
    if self.closed then return nil, "transport_closed" end
    if type(text) ~= "string" or #text > 262144 then return nil, "invalid_signal_text" end
    local decoded, decodeErr = Json.decode(text)
    if type(decoded) ~= 'table' then return nil, decodeErr or 'invalid_signal_bundle' end
    if decoded.protocol ~= 'stickman-p2p-manual' or decoded.version ~= 1 or decoded.to ~= self.localPlayerId
        or decoded.from ~= expectedPeerId or not validPlayerId(expectedPeerId) or expectedPeerId == self.localPlayerId
        or type(decoded.signals) ~= 'table' or #decoded.signals < 1 or #decoded.signals > 128 then
        return nil, 'signal_bundle_mismatch'
    end
    for _, signal in ipairs(decoded.signals) do
        if type(signal) ~= 'table' or not VALID[signal.kind] or not validPayload(signal.kind, signal.payload) then return nil, 'invalid_signal_entry' end
    end
    for _, signal in ipairs(decoded.signals) do
        local ok, err = self.peer.onSignal(expectedPeerId, signal.kind, signal.payload)
        if ok == false or ok == nil then return nil, err or 'signal_apply_failed' end
    end
    return true, #decoded.signals
end

function Manual:pendingCount() return #self.pending end
function Manual:close() self.closed = true; self.pending = {} end
return Manual

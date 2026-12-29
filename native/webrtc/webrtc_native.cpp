// webrtc_native.cpp
// Candidate LÖVE/LuaJIT binding for libdatachannel v0.25.0.
// All libdatachannel callbacks enqueue owned events; Lua is touched only by pollEvents().
#include <rtc/rtc.h>
extern "C" {
#include <lua.h>
#include <lauxlib.h>
}
#include <algorithm>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace {
constexpr size_t MAX_EVENTS = 256;
constexpr size_t MAX_QUEUED_BYTES = 1024 * 1024;
constexpr size_t MAX_MESSAGE_BYTES = 64 * 1024;

struct Peer {
    std::string key;
    int pc = -1;
    int dc = -1;
    bool remoteDescription = false;
    std::vector<std::pair<std::string, std::string>> earlyIce;
};

struct Event {
    std::string kind, peer, signalType, a, b;
    size_t bytes = 0;
};

std::mutex peersMutex, eventsMutex;
std::unordered_map<std::string, std::unique_ptr<Peer>> peers;
std::deque<Event> events;
size_t queuedBytes = 0;
size_t droppedEvents = 0;
int signalHandlerRef = LUA_NOREF;

void enqueue(Event event) {
    event.bytes = event.kind.size() + event.peer.size() + event.signalType.size()
        + event.a.size() + event.b.size();
    std::lock_guard<std::mutex> lock(eventsMutex);
    if (events.size() >= MAX_EVENTS || queuedBytes + event.bytes > MAX_QUEUED_BYTES) { ++droppedEvents; return; }
    queuedBytes += event.bytes;
    events.emplace_back(std::move(event));
}

Peer *peerFrom(void *ptr) { return static_cast<Peer *>(ptr); }

void onLocalDescription(int, const char *sdp, const char *type, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (!peer || !sdp || !type) return;
    enqueue({"signal", peer->key, type, sdp, ""});
}
void onLocalCandidate(int, const char *candidate, const char *mid, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (!peer || !candidate) return;
    enqueue({"signal", peer->key, "ice", candidate, mid ? mid : ""});
}
void onPeerState(int, rtcState state, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (!peer) return;
    enqueue({"state", peer->key, std::to_string(static_cast<int>(state)), "", ""});
}
void onChannelOpen(int, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (peer) enqueue({"open", peer->key, "", "", ""});
}
void onChannelClosed(int, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (peer) enqueue({"closed", peer->key, "", "", ""});
}
void onChannelError(int, const char *error, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (peer) enqueue({"error", peer->key, "", error ? error : "datachannel_error", ""});
}
void onChannelMessage(int, const char *message, int size, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (!peer || !message || size < 0 || static_cast<size_t>(size) > MAX_MESSAGE_BYTES) return;
    enqueue({"data", peer->key, "", std::string(message, static_cast<size_t>(size)), ""});
}

bool bindDataChannel(Peer *peer, int dc) {
    if (!peer || dc < 0) return false;
    peer->dc = dc;
    rtcSetUserPointer(dc, peer);
    return rtcSetOpenCallback(dc, onChannelOpen) >= 0
        && rtcSetClosedCallback(dc, onChannelClosed) >= 0
        && rtcSetErrorCallback(dc, onChannelError) >= 0
        && rtcSetMessageCallback(dc, onChannelMessage) >= 0;
}
void onIncomingDataChannel(int, int dc, void *ptr) {
    Peer *peer = peerFrom(ptr);
    if (peer) bindDataChannel(peer, dc);
}

void closePeer(Peer *peer) {
    if (!peer) return;
    if (peer->dc >= 0) {
        rtcClose(peer->dc);
        rtcDelete(peer->dc);
        peer->dc = -1;
    }
    if (peer->pc >= 0) {
        rtcClosePeerConnection(peer->pc);
        rtcDeletePeerConnection(peer->pc);
        peer->pc = -1;
    }
}

Peer *findPeer(const std::string &id) {
    auto it = peers.find(id);
    return it == peers.end() ? nullptr : it->second.get();
}

int l_available(lua_State *L) { lua_pushboolean(L, 1); return 1; }

int l_setSignalHandler(lua_State *L) {
    if (!lua_isfunction(L, 1) && !lua_isnil(L, 1))
        return luaL_error(L, "callback_or_nil_required");
    if (signalHandlerRef != LUA_NOREF) luaL_unref(L, LUA_REGISTRYINDEX, signalHandlerRef);
    signalHandlerRef = LUA_NOREF;
    if (lua_isfunction(L, 1)) {
        lua_pushvalue(L, 1);
        signalHandlerRef = luaL_ref(L, LUA_REGISTRYINDEX);
    }
    lua_pushboolean(L, 1);
    return 1;
}

int l_createPeer(lua_State *L) {
    const char *id = luaL_checkstring(L, 1);
    const bool initiator = lua_toboolean(L, 2) != 0;
    luaL_checktype(L, 3, LUA_TTABLE);
    if (!id || !*id) { lua_pushnil(L); lua_pushliteral(L, "invalid_peer_id"); return 2; }

    std::vector<std::string> servers;
    const size_t count = lua_objlen(L, 3);
    for (size_t i = 1; i <= count; ++i) {
        lua_rawgeti(L, 3, static_cast<int>(i));
        const char *server = luaL_checkstring(L, -1);
        std::string uri(server ? server : "");
        lua_pop(L, 1);
        if (uri.compare(0, 5, "stun:") != 0 && uri.compare(0, 6, "stuns:") != 0) {
            lua_pushnil(L); lua_pushliteral(L, "stun_only"); return 2;
        }
        servers.push_back(uri);
    }
    std::vector<const char *> serverPtrs;
    for (const auto &server : servers) serverPtrs.push_back(server.c_str());
    rtcConfiguration config{};
    config.iceServers = serverPtrs.empty() ? nullptr : serverPtrs.data();
    config.iceServersCount = static_cast<int>(serverPtrs.size());
    config.iceTransportPolicy = RTC_TRANSPORT_POLICY_ALL;
    config.disableFingerprintVerification = false;
    config.maxMessageSize = static_cast<int>(MAX_MESSAGE_BYTES);

    std::lock_guard<std::mutex> lock(peersMutex);
    if (findPeer(id)) { lua_pushnil(L); lua_pushliteral(L, "peer_exists"); return 2; }
    auto owned = std::unique_ptr<Peer>(new Peer());
    owned->key = id;
    owned->pc = rtcCreatePeerConnection(&config);
    if (owned->pc < 0) { lua_pushnil(L); lua_pushliteral(L, "peer_create_failed"); return 2; }
    Peer *peer = owned.get();
    rtcSetUserPointer(peer->pc, peer);
    bool ok = rtcSetLocalDescriptionCallback(peer->pc, onLocalDescription) >= 0
        && rtcSetLocalCandidateCallback(peer->pc, onLocalCandidate) >= 0
        && rtcSetStateChangeCallback(peer->pc, onPeerState) >= 0
        && rtcSetDataChannelCallback(peer->pc, onIncomingDataChannel) >= 0;
    if (ok && initiator) {
        int dc = rtcCreateDataChannel(peer->pc, "game");
        ok = bindDataChannel(peer, dc) && rtcSetLocalDescription(peer->pc, "offer") >= 0;
    }
    if (!ok) {
        closePeer(peer);
        lua_pushnil(L); lua_pushliteral(L, "peer_setup_failed"); return 2;
    }
    peers.emplace(peer->key, std::move(owned));
    lua_pushboolean(L, 1);
    return 1;
}

int l_onSignal(lua_State *L) {
    const char *id = luaL_checkstring(L, 1);
    const char *type = luaL_checkstring(L, 2);
    luaL_checktype(L, 3, LUA_TTABLE);
    std::lock_guard<std::mutex> lock(peersMutex);
    Peer *peer = findPeer(id);
    if (!peer) { lua_pushnil(L); lua_pushliteral(L, "peer_not_found"); return 2; }
    int result = RTC_ERR_INVALID;
    if (std::string(type) == "offer" || std::string(type) == "answer") {
        lua_getfield(L, 3, "sdp");
        const char *sdp = luaL_checkstring(L, -1);
        result = rtcSetRemoteDescription(peer->pc, sdp, type);
        lua_pop(L, 1);
        if (result >= 0) {
            peer->remoteDescription = true;
            for (const auto &candidate : peer->earlyIce)
                rtcAddRemoteCandidate(peer->pc, candidate.first.c_str(),
                    candidate.second.empty() ? nullptr : candidate.second.c_str());
            peer->earlyIce.clear();
            if (std::string(type) == "offer")
                result = rtcSetLocalDescription(peer->pc, "answer");
        }
    } else if (std::string(type) == "ice") {
        lua_getfield(L, 3, "candidate");
        const char *candidate = luaL_checkstring(L, -1);
        std::string cand(candidate);
        lua_pop(L, 1);
        lua_getfield(L, 3, "mid");
        const char *midValue = lua_tostring(L, -1);
        std::string mid = midValue ? midValue : "";
        lua_pop(L, 1);
        if (peer->remoteDescription)
            result = rtcAddRemoteCandidate(peer->pc, cand.c_str(), mid.empty() ? nullptr : mid.c_str());
        else {
            if (peer->earlyIce.size() >= 128) {
                lua_pushnil(L); lua_pushliteral(L, "ice_queue_full"); return 2;
            }
            peer->earlyIce.emplace_back(cand, mid);
            result = 0;
        }
    }
    lua_pushboolean(L, result >= 0);
    if (result < 0) { lua_pushliteral(L, "webrtc_signal_rejected"); return 2; }
    return 1;
}

int l_pollEvents(lua_State *L) {
    std::deque<Event> batch;
    {
        std::lock_guard<std::mutex> lock(eventsMutex);
        for (size_t i = 0; i < 64 && !events.empty(); ++i) {
            queuedBytes -= events.front().bytes;
            batch.emplace_back(std::move(events.front()));
            events.pop_front();
        }
    }
    size_t dropped = 0;
    {
        std::lock_guard<std::mutex> lock(eventsMutex);
        dropped = droppedEvents;
        droppedEvents = 0;
    }
    lua_newtable(L);
    int out = 1;
    if (dropped > 0) {
        lua_newtable(L);
        lua_pushliteral(L, "overflow"); lua_setfield(L, -2, "type");
        lua_pushnumber(L, static_cast<lua_Number>(dropped)); lua_setfield(L, -2, "dropped");
        lua_rawseti(L, -2, out++);
    }
    for (const Event &event : batch) {
        if (event.kind == "signal" && signalHandlerRef != LUA_NOREF) {
            lua_rawgeti(L, LUA_REGISTRYINDEX, signalHandlerRef);
            lua_pushlstring(L, event.peer.data(), event.peer.size());
            lua_pushlstring(L, event.signalType.data(), event.signalType.size());
            lua_newtable(L);
            if (event.signalType == "ice") {
                lua_pushlstring(L, event.a.data(), event.a.size()); lua_setfield(L, -2, "candidate");
                lua_pushlstring(L, event.b.data(), event.b.size()); lua_setfield(L, -2, "mid");
            } else {
                lua_pushlstring(L, event.a.data(), event.a.size()); lua_setfield(L, -2, "sdp");
                lua_pushlstring(L, event.signalType.data(), event.signalType.size()); lua_setfield(L, -2, "type");
            }
            if (lua_pcall(L, 3, 0, 0) != 0) lua_pop(L, 1);
            continue;
        }
        lua_newtable(L);
        lua_pushlstring(L, event.kind.data(), event.kind.size()); lua_setfield(L, -2, "type");
        lua_pushlstring(L, event.peer.data(), event.peer.size()); lua_setfield(L, -2, "peerId");
        if (!event.signalType.empty()) {
            lua_pushlstring(L, event.signalType.data(), event.signalType.size()); lua_setfield(L, -2, "state");
        }
        if (!event.a.empty()) {
            lua_pushlstring(L, event.a.data(), event.a.size()); lua_setfield(L, -2, event.kind == "data" ? "data" : "error");
        }
        lua_rawseti(L, -2, out++);
    }
    return 1;
}

int l_sendData(lua_State *L) {
    const char *id = luaL_checkstring(L, 1);
    size_t size = 0;
    const char *data = luaL_checklstring(L, 2, &size);
    if (size > MAX_MESSAGE_BYTES) { lua_pushnil(L); lua_pushliteral(L, "message_too_large"); return 2; }
    std::lock_guard<std::mutex> lock(peersMutex);
    Peer *peer = findPeer(id);
    if (!peer || peer->dc < 0) { lua_pushnil(L); lua_pushliteral(L, "datachannel_unavailable"); return 2; }
    if (!rtcIsOpen(peer->dc)) { lua_pushnil(L); lua_pushliteral(L, "datachannel_not_open"); return 2; }
    int result = rtcSendMessage(peer->dc, data, static_cast<int>(size));
    lua_pushboolean(L, result >= 0);
    if (result < 0) { lua_pushliteral(L, "send_failed"); return 2; }
    return 1;
}

int l_isOpen(lua_State *L) {
    const char *id = luaL_checkstring(L, 1);
    std::lock_guard<std::mutex> lock(peersMutex);
    Peer *peer = findPeer(id);
    lua_pushboolean(L, peer && peer->dc >= 0 && rtcIsOpen(peer->dc));
    return 1;
}

int l_closePeer(lua_State *L) {
    const char *id = luaL_checkstring(L, 1);
    std::unique_ptr<Peer> removed;
    {
        std::lock_guard<std::mutex> lock(peersMutex);
        auto it = peers.find(id);
        if (it != peers.end()) { removed = std::move(it->second); peers.erase(it); }
    }
    if (removed) closePeer(removed.get());
    lua_pushboolean(L, removed != nullptr);
    return 1;
}

int l_closeAll(lua_State *L) {
    (void)L;
    std::unordered_map<std::string, std::unique_ptr<Peer>> removed;
    {
        std::lock_guard<std::mutex> lock(peersMutex);
        removed.swap(peers);
    }
    for (auto &entry : removed) closePeer(entry.second.get());
    {
        std::lock_guard<std::mutex> lock(eventsMutex);
        events.clear(); queuedBytes = 0; droppedEvents = 0;
    }
    return 0;
}

const luaL_Reg functions[] = {
    {"available", l_available}, {"setSignalHandler", l_setSignalHandler},
    {"createPeer", l_createPeer}, {"onSignal", l_onSignal},
    {"pollEvents", l_pollEvents}, {"sendData", l_sendData},
    {"isOpen", l_isOpen}, {"closePeer", l_closePeer}, {"closeAll", l_closeAll},
    {nullptr, nullptr}
};
}

extern "C" __attribute__((visibility("default"))) int luaopen_webrtc_native(lua_State *L) {
    luaL_register(L, "webrtc_native", functions);
    return 1;
}

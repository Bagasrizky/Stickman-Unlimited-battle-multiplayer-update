-- online_p2p_bootstrap.lua
-- Serverless direct P2P bootstrap. No HTTP, room API, or signaling backend.
local WebRTC = require("online_webrtc")
local Manual = require("online_manual_signaling")
local P2P = {}
local adapter, manual, native

function P2P.configure(localPlayerId, iceServers)
    if adapter then return nil, 'already_configured' end
    local ok, result = pcall(require, 'webrtc_native')
    if not ok then return nil, 'native_webrtc_unavailable: ' .. tostring(result) end
    native = result
    local okAdapter, value = pcall(WebRTC.new, native, iceServers or {})
    if not okAdapter then native = nil; return nil, tostring(value) end
    adapter = value
    local okManual, manualValue = pcall(Manual.new, adapter, localPlayerId)
    if not okManual then adapter:closeAll(); adapter = nil; native = nil; return nil, tostring(manualValue) end
    manual = manualValue
    return true
end

function P2P.syncPeers(players, localPlayerId, role)
    if not adapter then return nil, 'not_configured' end
    return adapter.syncPeers(players, localPlayerId, role)
end

function P2P.update(dt)
    if adapter then adapter:update(dt) end
end

function P2P.exportFor(peerId)
    if not manual then return nil, 'not_configured' end
    return manual:exportFor(peerId)
end

function P2P.importFrom(text, expectedPeerId)
    if not manual then return nil, 'not_configured' end
    return manual:importFrom(text, expectedPeerId)
end

function P2P.isOpen(peerId)
    if not native then return false end
    local ok, value = pcall(native.isOpen, peerId)
    return ok and value == true
end

function P2P.send(packet, peerId)
    if not adapter then return nil, 'not_configured' end
    return adapter.sendData(packet, peerId)
end

function P2P.consumeEvents()
    if not adapter then return {} end
    return adapter:consumeEvents()
end

function P2P.close()
    if manual then manual:close() end
    if adapter then adapter:closeAll() end
    manual, adapter, native = nil, nil, nil
end

return P2P

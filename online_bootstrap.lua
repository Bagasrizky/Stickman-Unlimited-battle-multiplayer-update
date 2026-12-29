-- online_bootstrap.lua
-- Runtime composition root for the async online stack.
-- Call OnlineBootstrap.configure(httpsWorkerUrl) once during game startup.
-- The URL must be the deployed Cloudflare Worker HTTPS origin.
-- This module intentionally fails closed when either native bridge is missing.
local Online = require("online")
local WebRTC = require("online_webrtc")

local Bootstrap = {}
local configured = false
local httpDriver
local peerAdapter

function Bootstrap.configure(baseUrl)
    if configured then return true end
    if type(baseUrl) ~= "string" or not baseUrl:match("^https://")
        or baseUrl:find("YOUR%-WORKER%-URL") then
        return nil, "URL signaling Cloudflare belum dikonfigurasi"
    end

    local okHttp, httpOrError = pcall(require, "online_android_http")
    if not okHttp then
        return nil, "Native HTTPS Android belum tersedia: " .. tostring(httpOrError)
    end

    local okPeer, nativeOrError = pcall(require, "webrtc_native")
    if not okPeer then
        return nil, "Native WebRTC belum tersedia: " .. tostring(nativeOrError)
    end

    local okAdapter, adapterOrError = pcall(WebRTC.new, nativeOrError, {
        "stun:stun.l.google.com:19302"
    })
    if not okAdapter then
        return nil, "Gagal membuat adapter WebRTC: " .. tostring(adapterOrError)
    end

    httpDriver, peerAdapter = httpOrError.new(), adapterOrError
    local configuredOk, configureError = Online.configure(baseUrl, httpDriver, peerAdapter)
    if not configuredOk then
        httpDriver, peerAdapter = nil, nil
        return nil, configureError
    end
    configured = true
    return true
end

function Bootstrap.available()
    return configured and Online.available()
end

function Bootstrap.online()
    return Online
end

return Bootstrap

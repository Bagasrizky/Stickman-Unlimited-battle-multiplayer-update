local P2P
local role, localId, remoteId
local status = "Pilih Host atau Client untuk mulai tes."
local signalText = ""
local inputFocused = false
local dataChannelOpen = false
local receivedMessages = 0
local buttons = {}\nlocal lastPress = { time = -1, x = -10000, y = -10000 }
local font, smallFont

local STUN = { "stun:stun.l.google.com:19302" }
local MAX_SIGNAL_TEXT = 262144

local function setStatus(value)
    status = tostring(value or "")
end

local function closeTransport()
    if P2P then
        pcall(P2P.close)
    end
    P2P = nil
    role, localId, remoteId = nil, nil, nil
    dataChannelOpen = false
end

local function startTransport(selectedRole)
    closeTransport()
    local ok, module = pcall(require, "online_p2p_bootstrap")
    if not ok then
        setStatus("Modul Lua P2P gagal dimuat: " .. tostring(module))
        return
    end
    P2P = module
    role = selectedRole
    localId = selectedRole == "host" and "p1" or "p2"
    remoteId = selectedRole == "host" and "p2" or "p1"

    local configured, err = P2P.configure(localId, STUN)
    if not configured then
        closeTransport()
        setStatus("Native WebRTC belum siap: " .. tostring(err))
        return
    end
    local roster = {
        { id = "p1", host = true },
        { id = "p2" },
    }
    local synced, syncErr = P2P.syncPeers(roster, localId, selectedRole)
    if not synced then
        closeTransport()
        setStatus("Gagal membuat peer: " .. tostring(syncErr))
        return
    end
    setStatus(selectedRole == "host"
        and "Host siap. Tekan Ekspor Sinyal lalu kirim teks ke Client."
        or "Client siap. Tempel sinyal Host lalu tekan Impor Sinyal.")
end

local function exportSignal()
    if not P2P then setStatus("Pilih Host atau Client dahulu."); return end
    local bundle, err = P2P.exportFor(remoteId)
    if not bundle then
        setStatus("Belum ada sinyal untuk diekspor: " .. tostring(err))
        return
    end
    signalText = bundle
    local ok, clipboardErr = pcall(love.system.setClipboardText, bundle)
    if ok then
        setStatus("Sinyal disalin ke clipboard (" .. #bundle .. " karakter). Kirim ke perangkat lain. Ekspor lagi untuk ICE susulan.")
    else
        setStatus("Sinyal dibuat, tetapi clipboard gagal: " .. tostring(clipboardErr))
    end
end

local function pasteSignal()
    local ok, value = pcall(love.system.getClipboardText)
    if ok and type(value) == "string" then
        signalText = value:sub(1, MAX_SIGNAL_TEXT)
        setStatus("Teks clipboard ditempel (" .. #signalText .. " karakter).")
    else
        setStatus("Clipboard tidak bisa dibaca. Ketuk kotak teks dan tempel secara manual.")
    end
end

local function importSignal()
    if not P2P then setStatus("Pilih Host atau Client dahulu."); return end
    if signalText == "" then setStatus("Kotak sinyal masih kosong."); return end
    local ok, countOrError = P2P.importFrom(signalText, remoteId)
    if ok then
        setStatus("Sinyal berhasil diimpor (" .. tostring(countOrError) .. " item). Tunggu koneksi, lalu ekspor sinyal balasan/susulan.")
        signalText = ""
    else
        setStatus("Impor gagal: " .. tostring(countOrError))
    end
end

local function sendPing()
    if not P2P or not P2P.isOpen(remoteId) then
        setStatus("DataChannel belum OPEN. Selesaikan pertukaran Offer/Answer/ICE dahulu.")
        return
    end
    local ok, err = P2P.send({
        kind = "stickman-p2p-smoke",
        text = "Pesan tes dari " .. tostring(localId),
        sentAt = os.time(),
    }, remoteId)
    setStatus(ok and "Pesan tes terkirim langsung lewat DataChannel." or ("Gagal mengirim: " .. tostring(err)))
end

local function addButton(x, y, w, h, label, action)
    buttons[#buttons + 1] = { x = x, y = y, w = w, h = h, label = label, action = action }
    love.graphics.setColor(0.13, 0.22, 0.34, 1)
    love.graphics.rectangle("fill", x, y, w, h, 14, 14)
    love.graphics.setColor(0.85, 0.92, 1, 1)
    love.graphics.rectangle("line", x, y, w, h, 14, 14)
    love.graphics.setFont(font)
    love.graphics.printf(label, x + 10, y + h * 0.32, w - 20, "center")
end

function love.load()
    local w = love.graphics.getWidth()
    font = love.graphics.newFont(math.max(18, math.floor(w * 0.027)))
    smallFont = love.graphics.newFont(math.max(14, math.floor(w * 0.019)))
end

function love.update(dt)
    if not P2P then return end
    P2P.update(dt)
    dataChannelOpen = P2P.isOpen(remoteId)
    for _, event in ipairs(P2P.consumeEvents()) do
        if event.type == "gameplay" and type(event.packet) == "table" then
            receivedMessages = receivedMessages + 1
            setStatus("Pesan diterima dari " .. tostring(event.peerId) .. ": " .. tostring(event.packet.text or event.packet.kind))
        elseif event.type == "signal_error" or event.type == "native_error" or event.type == "invalid_packet" then
            setStatus("Jaringan: " .. tostring(event.error or event.type))
        end
    end
end

function love.draw()
    local w, h = love.graphics.getDimensions()
    buttons = {}
    love.graphics.clear(0.035, 0.055, 0.085, 1)
    love.graphics.setColor(0.92, 0.96, 1, 1)
    love.graphics.setFont(font)
    love.graphics.printf("STICKMAN — TES KONEKSI P2P", 28, 34, w - 56, "center")
    love.graphics.setFont(smallFont)
    love.graphics.setColor(0.65, 0.76, 0.9, 1)
    love.graphics.printf("Tes transport WebRTC Android. Ini aplikasi tes jaringan, bukan versi game.", 32, 86, w - 64, "center")

    if not P2P then
        addButton(w * 0.1, h * 0.34, w * 0.8, 100, "BUAT HOST (p1)", function() startTransport("host") end)
        addButton(w * 0.1, h * 0.48, w * 0.8, 100, "GABUNG CLIENT (p2)", function() startTransport("client") end)
    else
        love.graphics.setColor(0.85, 0.92, 1, 1)
        love.graphics.setFont(font)
        love.graphics.printf((role == "host" and "HOST p1 → CLIENT p2" or "CLIENT p2 → HOST p1"), 28, h * 0.14, w - 56, "center")
        love.graphics.setFont(smallFont)
        love.graphics.setColor(dataChannelOpen and 0.3 or 1, dataChannelOpen and 0.95 or 0.72, dataChannelOpen and 0.5 or 0.35, 1)
        love.graphics.printf("DataChannel: " .. (dataChannelOpen and "OPEN" or "MENUNGGU"), 28, h * 0.18, w - 56, "center")

        addButton(w * 0.08, h * 0.23, w * 0.84, 76, "1. EKSPOR & SALIN SINYAL", exportSignal)
        addButton(w * 0.08, h * 0.32, w * 0.4, 76, "TEMPEL CLIPBOARD", pasteSignal)
        addButton(w * 0.52, h * 0.32, w * 0.4, 76, "2. IMPOR SINYAL", importSignal)

        local boxY, boxH = h * 0.43, h * 0.23
        love.graphics.setColor(0.08, 0.12, 0.18, 1)
        love.graphics.rectangle("fill", w * 0.06, boxY, w * 0.88, boxH, 12, 12)
        love.graphics.setColor(inputFocused and 0.4 or 0.25, inputFocused and 0.75 or 0.4, 0.95, 1)
        love.graphics.rectangle("line", w * 0.06, boxY, w * 0.88, boxH, 12, 12)
        love.graphics.setFont(smallFont)
        love.graphics.setColor(0.86, 0.91, 1, 1)
        local preview = signalText
        if #preview > 1200 then preview = preview:sub(1, 1200) .. "\n... (teks dipotong di tampilan; total " .. #signalText .. " karakter)" end
        if preview == "" then preview = "Ketuk area ini, lalu tempel teks sinyal yang diterima." end
        love.graphics.printf(preview, w * 0.08, boxY + 12, w * 0.84, "left")

        addButton(w * 0.08, h * 0.69, w * 0.84, 76, "3. KIRIM PESAN TES", sendPing)
        addButton(w * 0.08, h * 0.78, w * 0.84, 76, "TUTUP KONEKSI", function()
            closeTransport()
            setStatus("Koneksi ditutup. Pilih Host atau Client untuk mulai lagi.")
        end)
        love.graphics.setColor(0.65, 0.78, 0.92, 1)
        love.graphics.printf("Pesan diterima: " .. receivedMessages .. ". Ulangi ekspor/impor untuk kandidat ICE susulan.", 24, h * 0.88, w - 48, "center")
    end

    love.graphics.setFont(smallFont)
    love.graphics.setColor(1, 0.84, 0.45, 1)
    love.graphics.printf(status, 28, h * 0.93, w - 56, "center")
end

local function handlePress(x, y)
    for _, button in ipairs(buttons) do
        if x >= button.x and x <= button.x + button.w and y >= button.y and y <= button.y + button.h then
            button.action()
            return
        end
    end
    local w, h = love.graphics.getDimensions()
    if P2P and x >= w * 0.06 and x <= w * 0.94 and y >= h * 0.43 and y <= h * 0.66 then
        inputFocused = true
        love.keyboard.setTextInput(true)
    else
        inputFocused = false
        love.keyboard.setTextInput(false)
    end
end

function love.mousepressed(x, y, button)
    if button == 1 then handlePress(x, y) end
end

function love.touchpressed(id, x, y)
    handlePress(x, y)
end

function love.textinput(text)
    if inputFocused and #signalText < MAX_SIGNAL_TEXT then
        signalText = signalText .. text
    end
end

function love.keypressed(key)
    if key == "backspace" and inputFocused then
        signalText = signalText:sub(1, -2)
    elseif key == "return" or key == "escape" then
        inputFocused = false
        love.keyboard.setTextInput(false)
    end
end

function love.quit()
    closeTransport()
end

local Online = require("online")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fixture()
    local driver = { pending = {}, events = {}, closed = false }
    function driver.start(id, method, url, body)
        driver.pending[id] = { method=method, url=url, body=body }
        return true
    end
    function driver.poll()
        local events = driver.events
        driver.events = {}
        return events
    end
    function driver.cancel(id) driver.pending[id] = nil; return true end
    function driver.close() driver.closed = true end

    local peer = { closed = 0 }
    function peer.available() return true end
    function peer.setSignalHandler(fn) peer.signalHandler = fn end
    function peer.closeAll() peer.closed = peer.closed + 1 end

    return driver, peer
end

test("exposes a safe offline state before configuration", function()
    Online.leave()
    assert(Online.state().status == "offline")
    assert(not Online.available())
end)

test("configures with a genuinely asynchronous HTTP driver", function()
    local driver, peer = fixture()
    assert(Online.configure("https://signal.example", driver, peer))
    assert(Online.available())
    assert(Online.state().status == "offline")
    assert(Online.leave())
end)

test("rejects synchronous-only HTTP transports", function()
    local driver, peer = fixture()
    local syncOnly = { request = function() return 200, {} end }
    local ok, err = Online.configure("https://signal.example", syncOnly, peer)
    assert(ok == nil and err == "Async HTTP driver tidak tersedia")
end)

test("rejects non-HTTPS configuration", function()
    local driver, peer = fixture()
    local ok, err = Online.configure("http://signal.example", driver, peer)
    assert(ok == nil and err == "baseUrl wajib HTTPS")
end)

test("create room remains asynchronous until native completion", function()
    local driver, peer = fixture()
    assert(Online.configure("https://signal.example", driver, peer))
    local completed
    local id = assert(Online.createRoom(function(ok) completed = ok end))
    assert(type(id) == "number")
    assert(completed == nil)
    assert(Online.state().status == "connecting")
    assert(driver.pending[id] and driver.pending[id].url:match("/rooms$"))
    Online.leave()
end)

io.write("All online facade tests passed.\n")

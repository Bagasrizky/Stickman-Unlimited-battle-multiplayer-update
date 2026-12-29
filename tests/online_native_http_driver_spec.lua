local Driver = require("online_native_http_driver")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fakeNative()
    local native = { starts = {}, events = {}, cancelled = {}, closed = 0 }
    function native.start(id, method, url, body)
        native.starts[#native.starts + 1] = {id=id, method=method, url=url, body=body}
        return true
    end
    function native.poll()
        local events = native.events
        native.events = {}
        return events
    end
    function native.cancel(id) native.cancelled[#native.cancelled + 1] = id; return true end
    function native.close() native.closed = native.closed + 1 end
    return native
end

test("requires complete native asynchronous API", function()
    assert(not pcall(Driver.new, {}))
    assert(not pcall(Driver.new, {start=function() end, poll=function() end}))
end)

test("forwards HTTPS request to native queue", function()
    local native = fakeNative()
    local driver = Driver.new(native)
    assert(driver.start(7, "POST", "https://signal.example/rooms", {room="x"}))
    assert(#native.starts == 1 and native.starts[1].id == 7)
    assert(native.starts[1].body.room == "x")
end)

test("rejects unsafe or malformed requests before native call", function()
    local native = fakeNative()
    local driver = Driver.new(native)
    local _, httpsErr = driver.start(1, "GET", "http://signal.example")
    local _, methodErr = driver.start(2, "PUT", "https://signal.example")
    local _, bodyErr = driver.start(3, "POST", "https://signal.example", "raw")
    assert(httpsErr == "https_required", tostring(httpsErr))
    assert(methodErr == "unsupported_method", tostring(methodErr))
    assert(bodyErr == "body_must_be_table", tostring(bodyErr))
    assert(#native.starts == 0)
end)

test("returns completion events and rejects malformed event lists", function()
    local native = fakeNative()
    local driver = Driver.new(native)
    native.events = {{id=4, status=200, payload={ok=true}}}
    local events = driver.poll()
    assert(#events == 1 and events[1].payload.ok)
    native.poll = function() return "invalid" end
    assert(not pcall(driver.poll))
end)

test("cancels and closes native transport once", function()
    local native = fakeNative()
    local driver = Driver.new(native)
    assert(driver.cancel(9))
    driver.close(); driver.close()
    assert(native.cancelled[1] == 9 and native.closed == 1)
    assert(not driver.start(1, "GET", "https://signal.example"))
    assert(#driver.poll() == 0)
end)

io.write("All online native HTTP driver tests passed.\n")

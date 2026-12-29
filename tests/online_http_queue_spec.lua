local Queue = require("online_http_queue")

local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n")
        os.exit(1)
    end
    io.write("PASS: " .. name .. "\n")
end

local function fakeDriver()
    local driver = { started = {}, events = {}, cancelled = {} }
    function driver.start(id, method, url, body)
        driver.started[#driver.started + 1] = { id=id, method=method, url=url, body=body }
        return true
    end
    function driver.poll()
        local events = driver.events
        driver.events = {}
        return events
    end
    function driver.cancel(id) driver.cancelled[#driver.cancelled + 1] = id end
    return driver
end

test("queues HTTPS requests without invoking callbacks before update", function()
    local driver, result = fakeDriver(), nil
    local queue = Queue.new(driver)
    local id = assert(queue:request("POST", "https://signal.example/rooms", {}, function(ok, status, body)
        result = {ok=ok, status=status, body=body}
    end))
    assert(id == 1 and #driver.started == 1 and result == nil)
    driver.events[1] = { id=id, status=201, payload={code="AB23CD"} }
    queue:update(0.016)
    assert(result and result.ok and result.status == 201)
    assert(result.body.code == "AB23CD")
end)

test("rejects plaintext URLs, unsupported methods, and missing callbacks", function()
    local queue = Queue.new(fakeDriver())
    local _, httpsErr = queue:request("GET", "http://signal.example", nil, function() end)
    local _, methodErr = queue:request("PUT", "https://signal.example", nil, function() end)
    local _, callbackErr = queue:request("GET", "https://signal.example", nil, nil)
    assert(httpsErr == "https_required", tostring(httpsErr))
    assert(methodErr == "unsupported_method", tostring(methodErr))
    assert(callbackErr == "callback_required", tostring(callbackErr))
end)

test("delivers HTTP errors and malformed responses explicitly", function()
    local driver, results = fakeDriver(), {}
    local queue = Queue.new(driver)
    for i=1,2 do
        assert(queue:request("GET", "https://signal.example/rooms", nil, function(ok, status, body, err)
            results[#results+1] = {ok=ok, status=status, body=body, err=err}
        end))
    end
    driver.events = {
        {id=1, status=503, payload={error="temporarily_unavailable"}},
        {id=2, status=200, payload="not-json"}
    }
    queue:update(0)
    assert(results[1].ok == false and results[1].err == "temporarily_unavailable")
    assert(results[2].ok == false and results[2].err == "invalid_http_response")
end)

test("times out pending requests and cancels the native operation", function()
    local driver, result = fakeDriver(), nil
    local queue = Queue.new(driver, {timeout=2})
    local id = assert(queue:request("GET", "https://signal.example/rooms", nil, function(ok, _, _, err)
        result = {ok=ok, err=err}
    end))
    queue:update(1)
    assert(result == nil)
    queue:update(1)
    assert(result and result.ok == false and result.err == "request_timeout")
    assert(driver.cancelled[1] == id)
end)

test("enforces pending limit and supports cancellation and close", function()
    local driver, results = fakeDriver(), {}
    local queue = Queue.new(driver, {maxPending=1})
    local first = assert(queue:request("GET", "https://signal.example/a", nil, function(_,_,_,err)
        results[#results+1] = err
    end))
    assert(select(2, queue:request("GET", "https://signal.example/b", nil, function() end)) == "too_many_pending_requests")
    assert(queue:cancel(first))
    assert(results[1] == "request_cancelled")
    assert(queue:request("GET", "https://signal.example/c", nil, function(_,_,_,err)
        results[#results+1] = err
    end))
    queue:close()
    assert(results[2] == "transport_closed")
    assert(select(2, queue:request("GET", "https://signal.example/d", nil, function() end)) == "transport_closed")
end)

io.write("All online HTTP queue tests passed.\n")

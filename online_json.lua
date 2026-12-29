-- online_json.lua
-- Small self-contained JSON codec for the Android native HTTPS bridge.
-- Objects decode to tables; arrays decode to tables with integer keys.
local Json = {}
local ARRAY = {}
Json.array = function(value) return setmetatable(value or {}, ARRAY) end
Json.null = setmetatable({}, { __tostring = function() return "null" end })

local function isArray(value)
    local count, max = 0, 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
        count = count + 1
        if key > max then max = key end
    end
    if count == 0 then return getmetatable(value) == ARRAY, 0 end
    return count == max, max
end

local function quote(value)
    return '"' .. value:gsub('[%z\1-\31\\"]', function(ch)
        local escapes = { ['"']='\\"', ['\\']='\\\\', ['\b']='\\b',
            ['\f']='\\f', ['\n']='\\n', ['\r']='\\r', ['\t']='\\t' }
        return escapes[ch] or string.format("\\u%04x", ch:byte())
    end) .. '"'
end

local function encodeValue(value, stack)
    local kind = type(value)
    if value == Json.null then return "null" end
    if kind == "nil" then error("cannot_encode_nil") end
    if kind == "boolean" then return value and "true" or "false" end
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then error("invalid_number") end
        return string.format("%.17g", value)
    end
    if kind == "string" then return quote(value) end
    if kind ~= "table" then error("unsupported_json_type") end
    if stack[value] then error("json_cycle") end
    stack[value] = true
    local array, length = isArray(value)
    local parts = {}
    if array then
        for i = 1, length do parts[i] = encodeValue(value[i], stack) end
        stack[value] = nil
        return "[" .. table.concat(parts, ",") .. "]"
    end
    for key, item in pairs(value) do
        if type(key) ~= "string" then error("json_object_key_must_be_string") end
        parts[#parts + 1] = quote(key) .. ":" .. encodeValue(item, stack)
    end
    table.sort(parts)
    stack[value] = nil
    return "{" .. table.concat(parts, ",") .. "}"
end

function Json.encode(value)
    return encodeValue(value, {})
end

local function utf8(code)
    if code <= 0x7f then return string.char(code) end
    if code <= 0x7ff then
        return string.char(0xc0 + math.floor(code / 64), 0x80 + code % 64)
    end
    if code <= 0xffff then
        return string.char(0xe0 + math.floor(code / 4096),
            0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
    end
    return string.char(0xf0 + math.floor(code / 262144),
        0x80 + math.floor(code / 4096) % 64,
        0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
end

function Json.decode(source)
    if type(source) ~= "string" then return nil, "json_input_must_be_string" end
    local pos, length = 1, #source
    local function fail(message) error(message .. " at byte " .. pos) end
    local function skip()
        while pos <= length and source:sub(pos, pos):match("%s") do pos = pos + 1 end
    end
    local parseValue
    local function parseString()
        if source:sub(pos, pos) ~= '"' then fail("expected_string") end
        pos = pos + 1
        local out, start = {}, pos
        while pos <= length do
            local ch = source:sub(pos, pos)
            if ch == '"' then
                out[#out + 1] = source:sub(start, pos - 1)
                pos = pos + 1
                return table.concat(out)
            elseif ch == "\\" then
                out[#out + 1] = source:sub(start, pos - 1)
                pos = pos + 1
                local esc = source:sub(pos, pos)
                local simple = { ['"']='"', ['\\']='\\', ['/']='/', b='\b', f='\f',
                    n='\n', r='\r', t='\t' }
                if simple[esc] then
                    out[#out + 1] = simple[esc]; pos = pos + 1
                elseif esc == "u" then
                    local hex = source:sub(pos + 1, pos + 4)
                    if not hex:match("^%x%x%x%x$") then fail("invalid_unicode_escape") end
                    local code = tonumber(hex, 16); pos = pos + 5
                    if code >= 0xd800 and code <= 0xdbff then
                        if source:sub(pos, pos + 1) ~= "\\u" then fail("missing_low_surrogate") end
                        local lowHex = source:sub(pos + 2, pos + 5)
                        local low = tonumber(lowHex, 16)
                        if not low or low < 0xdc00 or low > 0xdfff then fail("invalid_low_surrogate") end
                        code = 0x10000 + (code - 0xd800) * 0x400 + low - 0xdc00
                        pos = pos + 6
                    elseif code >= 0xdc00 and code <= 0xdfff then fail("unexpected_low_surrogate") end
                    out[#out + 1] = utf8(code)
                else fail("invalid_escape") end
                start = pos
            elseif ch:byte() < 32 then fail("control_character_in_string")
            else pos = pos + 1 end
        end
        fail("unterminated_string")
    end
    local function parseNumber()
        local token = source:sub(pos):match("^-?%d+%.?%d*[eE]?[+-]?%d*")
        if not token or token == "" or token:match("^-?0%d")
            or (token:find("%.") and not token:match("%.%d+"))
            or (token:find("[eE]") and not token:match("[eE][+-]?%d+$")) then
            fail("invalid_number")
        end
        local value = tonumber(token)
        if not value then fail("invalid_number") end
        pos = pos + #token
        return value
    end
    local function parseArray()
        pos = pos + 1; skip()
        local out = Json.array()
        if source:sub(pos, pos) == "]" then pos = pos + 1; return out end
        while true do
            out[#out + 1] = parseValue(); skip()
            local ch = source:sub(pos, pos); pos = pos + 1
            if ch == "]" then return out end
            if ch ~= "," then fail("expected_array_separator") end
            skip()
        end
    end
    local function parseObject()
        pos = pos + 1; skip()
        local out = {}
        if source:sub(pos, pos) == "}" then pos = pos + 1; return out end
        while true do
            if source:sub(pos, pos) ~= '"' then fail("expected_object_key") end
            local key = parseString(); skip()
            if source:sub(pos, pos) ~= ":" then fail("expected_colon") end
            pos = pos + 1; skip()
            if out[key] ~= nil then fail("duplicate_object_key") end
            out[key] = parseValue(); skip()
            local ch = source:sub(pos, pos); pos = pos + 1
            if ch == "}" then return out end
            if ch ~= "," then fail("expected_object_separator") end
            skip()
        end
    end
    parseValue = function()
        skip()
        local ch = source:sub(pos, pos)
        if ch == '"' then return parseString() end
        if ch == "{" then return parseObject() end
        if ch == "[" then return parseArray() end
        if ch == "-" or ch:match("%d") then return parseNumber() end
        if source:sub(pos, pos + 3) == "true" then pos = pos + 4; return true end
        if source:sub(pos, pos + 4) == "false" then pos = pos + 5; return false end
        if source:sub(pos, pos + 3) == "null" then pos = pos + 4; return Json.null end
        fail("unexpected_token")
    end
    local ok, value = pcall(parseValue)
    if not ok then return nil, tostring(value) end
    skip()
    if pos <= length then return nil, "trailing_data at byte " .. pos end
    return value
end

return Json

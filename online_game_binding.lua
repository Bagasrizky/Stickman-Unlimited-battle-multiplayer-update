-- online_game_binding.lua
-- Small, explicit adapter between the online session protocol and the game.
-- The game supplies callbacks so this module never guesses its internal state
-- layout and never calls the LAN Net object.
local Session = require("online_game_session")

local Binding = {}
Binding.__index = Binding

local function playerNumber(id)
    if type(id) ~= "string" then return nil end
    return tonumber(id:match("^p([1-4])$"))
end

local function validHooks(hooks)
    return type(hooks) == "table"
        and type(hooks.captureFrame) == "function"
        and type(hooks.applyRemoteInput) == "function"
        and type(hooks.applyFrame) == "function"
        and type(hooks.readLocalInput) == "function"
end

function Binding.new(online, hooks)
    assert(type(online) == "table" and type(online.state) == "function",
        "online facade wajib tersedia")
    assert(validHooks(hooks), "game hooks belum lengkap")
    local room = online.state()
    assert(room.status == "playing", "match_belum_dimulai")
    assert(type(room.roomCode) == "string" and #room.roomCode == 6, "room_code_invalid")
    local localNumber = playerNumber(room.playerId)
    assert(localNumber, "local_player_id_invalid")

    local session = Session.new(room, room.roomCode, localNumber, room.role, room.players)
    return setmetatable({
        online = online,
        hooks = hooks,
        session = session,
        role = room.role,
        closed = false,
        lastError = nil,
    }, Binding)
end

function Binding:update(dt)
    if self.closed then return nil, "binding_closed" end
    local input
    if self.role == "client" then
        input = self.hooks.readLocalInput()
        if type(input) ~= "table" then input = {} end
    end
    local ok, err = self.session:update(
        dt,
        input,
        self.hooks.captureFrame,
        self.hooks.applyRemoteInput,
        self.hooks.applyFrame
    )
    if not ok then self.lastError = err; return nil, err end
    return true
end

function Binding:close()
    if self.closed then return end
    self.closed = true
    self.session:close()
end

return Binding

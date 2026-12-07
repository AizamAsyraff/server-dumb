-- Live remote spy. Hooks __namecall on the game metatable and appends one
-- JSON line per FireServer / InvokeServer call.
local M = {}

local env = __require("core.env")
local fs = __require("core.fs")
local json = __require("core.json")
local util = __require("core.util")
local log = __require("core.log")
local sched = __require("core.sched")

local state = {
    active = false,
    path = nil,
    original = nil,
    mt = nil,
    buffer = {},
    recent = {},
    generating = false,
    lastKey = nil,
    lastKeyAt = 0,
    dropped = 0,
    batches = 0,
}

local RECENT_MAX = 80

local function summarize(value, depth)
    if value == nil then
        return nil
    end
    local t = type(value)
    if t == "string" then
        return util.trim(value, 400)
    end
    if t == "number" or t == "boolean" then
        return value
    end
    if t == "table" then
        if depth >= 3 then
            return { __type = "table", size = util.countKeys(value) }
        end
        local out = {}
        local n = 0
        for key, val in pairs(value) do
            n = n + 1
            if n > 24 then
                break
            end
            out[tostring(key)] = summarize(val, depth + 1)
        end
        return out
    end
    local vt = util.typeOf(value)
    if vt == "Instance" then
        local ok, class = pcall(function()
            return value.ClassName
        end)
        return {
            __type = "Instance",
            class = ok and class or "Unknown",
            path = util.fullName(value),
        }
    end
    if vt ~= t then
        local ok, str = pcall(tostring, value)
        return { __type = vt, value = ok and str or "?" }
    end
    return tostring(value)
end

local function record(remote, method, packed)
    if not state.active then
        return
    end
    local count = packed.n or #packed
    local args = {}
    local first = nil
    for i = 1, count do
        args[i] = summarize(packed[i], 0)
        if i == 1 then
            first = args[i]
        end
    end

    local path = util.fullName(remote)
    local now = math.floor((env.tick() or os.clock()) * 1000)
    local key = path .. "|" .. method .. "|" .. tostring(count)
    if type(first) ~= "table" then
        key = key .. "|" .. tostring(first)
    end
    if key == state.lastKey and (now - state.lastKeyAt) < 40 then
        state.dropped = state.dropped + 1
        return
    end
    state.lastKey = key
    state.lastKeyAt = now

    local caller = nil
    if debug and debug.info then
        local okInfo, source = pcall(debug.info, 2, "s")
        if okInfo and source then
            caller = tostring(source)
        end
    end

    local class = util.classOf(remote)
    local entry = {
        t = now,
        remote = path,
        name = path:match("([^%.]+)$") or path,
        class = class,
        method = method,
        caller = caller,
        args = args,
    }
    state.recent[#state.recent + 1] = entry
    if #state.recent > RECENT_MAX then
        table.remove(state.recent, 1)
    end

    state.buffer[#state.buffer + 1] = json.encode(entry, false)
end

function M.flush()
    if #state.buffer == 0 or not state.path then
        return 0
    end
    local text = table.concat(state.buffer, "\n") .. "\n"
    state.buffer = {}
    if fs.append(state.path, text) then
        state.batches = state.batches + 1
        return #text
    end
    log.warn("spy: append failed")
    return 0
end

function M.start(path)
    if state.active then
        return true
    end
    if not env.getrawmetatable then
        return false, "getrawmetatable unavailable"
    end
    local okMt, mt = pcall(env.getrawmetatable, game)
    if not okMt or type(mt) ~= "table" then
        return false, "game metatable unavailable"
    end
    if type(mt.__namecall) ~= "function" then
        return false, "__namecall not found"
    end
    if not env.getnamecallmethod then
        return false, "getnamecallmethod unavailable"
    end
    if env.genv.__SERVER_DUMB_SPY_ACTIVE then
        return false, "spy already active"
    end

    state.mt = mt
    state.original = mt.__namecall
    state.path = path
    state.recent = {}
    state.buffer = {}
    state.dropped = 0
    state.batches = 0

    local original = state.original
    local wrapper = function(self, ...)
        local method = nil
        if env.getnamecallmethod then
            local okMethod, value = pcall(env.getnamecallmethod)
            if okMethod then
                method = value
            end
        end
        if state.active and not state.generating and (method == "FireServer" or method == "InvokeServer") then
            state.generating = true
            local okPack, packed = pcall(table.pack, ...)
            if okPack then
                pcall(record, self, method, packed)
            end
            state.generating = false
        end
        return original(self, ...)
    end

    if env.newcclosure then
        local okWrap, wrapped = pcall(env.newcclosure, wrapper)
        if okWrap and type(wrapped) == "function" then
            wrapper = wrapped
        end
    end

    if env.setreadonly then
        pcall(env.setreadonly, mt, false)
    end
    local okSet, errSet = pcall(function()
        mt.__namecall = wrapper
    end)
    if env.setreadonly then
        pcall(env.setreadonly, mt, true)
    end
    if not okSet then
        return false, "could not replace __namecall: " .. tostring(errSet)
    end

    state.active = true
    env.genv.__SERVER_DUMB_SPY_ACTIVE = true
    sched.spawn(function()
        while state.active do
            sched.wait(1)
            pcall(M.flush)
        end
        pcall(M.flush)
    end)

    log.info("spy active: " .. tostring(path))
    return true
end

function M.stop()
    if not state.active then
        return false
    end
    state.active = false
    env.genv.__SERVER_DUMB_SPY_ACTIVE = nil
    pcall(M.flush)
    if state.mt and state.original then
        if env.setreadonly then
            pcall(env.setreadonly, state.mt, false)
        end
        pcall(function()
            state.mt.__namecall = state.original
        end)
        if env.setreadonly then
            pcall(env.setreadonly, state.mt, true)
        end
    end
    state.mt = nil
    state.original = nil
    log.info("spy stopped")
    return true
end

function M.isActive()
    return state.active
end

function M.stats()
    return {
        active = state.active,
        batches = state.batches,
        dropped = state.dropped,
        buffered = #state.buffer,
    }
end

function M.flushNow()
    return M.flush()
end

-- Newest-first copy for the in-game menu feed.
function M.recent(limit)
    local out = {}
    local max = limit or RECENT_MAX
    for i = #state.recent, 1, -1 do
        out[#out + 1] = state.recent[i]
        if #out >= max then
            break
        end
    end
    return out
end

function M.clearRecent()
    state.recent = {}
end

return M

-- Remote registry, path resolution and a small client-side remote caller.
-- Registry data is shared with capture so the menu sees the same list.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local json = __require("core.json")
local sched = __require("core.sched")
local util = __require("core.util")
local capture = __require("capture.session")
local spy = __require("spy.remote_spy")
local remotesCollector = __require("collectors.remotes")

local unpackFn = table.unpack or unpack

local state = {
    cache = {},
    index = {},
    lastScan = 0,
    lastIndex = 0,
}

local function now()
    local ok, value = pcall(env.tick)
    if ok and type(value) == "number" then
        return value
    end
    return os.time()
end

local function scanRoots()
    local roots = { refs.ReplicatedStorage, refs.ReplicatedFirst }
    local Players = refs.Players
    if Players and Players.LocalPlayer then
        roots[#roots + 1] = Players.LocalPlayer
    end
    local nodes = {}
    for i = 1, #roots do
        local root = roots[i]
        if root then
            local ok, list = pcall(function()
                return root:GetDescendants()
            end)
            if ok and type(list) == "table" then
                for j = 1, #list do
                    nodes[#nodes + 1] = list[j]
                end
            end
        end
    end
    return nodes
end

function M.list(force)
    local live = capture.remotes()
    if type(live) == "table" and #live > 0 then
        state.cache = live
        return live
    end
    if not force and #state.cache > 0 and now() - state.lastScan < 20 then
        return state.cache
    end
    local ok, list = pcall(remotesCollector.collect, scanRoots())
    if ok and type(list) == "table" then
        state.cache = list
        state.lastScan = now()
    end
    return state.cache
end

function M.refresh()
    state.lastScan = 0
    state.lastIndex = 0
    state.index = {}
    return M.list(true)
end

function M.instances(force)
    if not force and now() - state.lastIndex < 15 and next(state.index) ~= nil then
        return state.index
    end
    local map = {}
    local nodes = scanRoots()
    for i = 1, #nodes do
        local inst = nodes[i]
        local ok, path = pcall(function()
            return inst:GetFullName()
        end)
        if ok and path then
            map[path] = inst
        end
        sched.maybeYield(1000)
    end
    state.index = map
    state.lastIndex = now()
    return map
end

function M.resolve(path)
    if type(path) ~= "string" then
        return nil
    end
    local target = M.instances()[path]
    if target and target.Parent then
        return target
    end
    state.lastIndex = 0
    target = M.instances(true)[path]
    if target and target.Parent then
        return target
    end
    return nil
end

local function isArray(tbl)
    local count = 0
    for key in pairs(tbl) do
        if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then
            return false, 0
        end
        count = count + 1
    end
    return true, count
end

function M.parseArgs(text)
    if type(text) ~= "string" then
        return {}, nil
    end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return {}, nil
    end
    local decoded, err = json.decode(text)
    if decoded == nil and err then
        return nil, err
    end
    if type(decoded) ~= "table" then
        return { decoded }, nil
    end
    local array = isArray(decoded)
    if array then
        return decoded, nil
    end
    return { decoded }, nil
end

function M.call(path, argsText)
    local target = M.resolve(path)
    if not target then
        return false, "remote not found"
    end
    local args, err = M.parseArgs(argsText)
    if not args then
        return false, "args: " .. tostring(err)
    end
    local class = target.ClassName
    local ok, result
    if class == "RemoteFunction" then
        ok, result = pcall(target.InvokeServer, target, unpackFn(args))
    elseif class == "RemoteEvent" or class == "UnreliableRemoteEvent" then
        ok, result = pcall(target.FireServer, target, unpackFn(args))
    else
        return false, "unsupported class: " .. tostring(class)
    end
    if not ok then
        return false, tostring(result)
    end
    return true, result
end

function M.recent(limit)
    return spy.recent(limit)
end

function M.clearRecent()
    spy.clearRecent()
end

function M.spyActive()
    return spy.isActive()
end

function M.startSpy()
    return capture.startSpy()
end

function M.stopSpy()
    return capture.stopSpy()
end

function M.copy(text)
    if not env.setclipboard then
        return false, "clipboard unavailable"
    end
    local ok, err = pcall(env.setclipboard, tostring(text))
    if ok then
        return true
    end
    return false, tostring(err)
end

function M.describe(entry)
    if type(entry) ~= "table" then
        return "?"
    end
    local clock = os.date("%H:%M:%S", math.floor((entry.t or 0) / 1000))
    local args = json.encode(entry.args or {}, false)
    if #args > 120 then
        args = args:sub(1, 117) .. "..."
    end
    return string.format("%s %s %s(%s)", clock, tostring(entry.class or "?"), tostring(entry.name or "?"), args)
end

function M.count()
    return #M.list()
end

return M

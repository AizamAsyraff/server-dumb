-- server-dumb build
-- generated: 2026-12-07T19:14:36Z
-- do not edit dist directly; edit src/ and run tools/build.ps1

local __defs = {}
local __cache = {}
local __loading = {}

local function __define(name, factory)
    __defs[name] = factory
end

local function __require(name)
    local cached = __cache[name]
    if cached ~= nil then
        return cached
    end
    if __loading[name] then
        error("module cycle: " .. name)
    end
    local factory = __defs[name]
    if not factory then
        error("unknown module: " .. name)
    end
    __loading[name] = true
    local ok, result = pcall(factory)
    __loading[name] = nil
    if not ok then
        error("module failed: " .. name .. " -> " .. tostring(result), 0)
    end
    __cache[name] = result
    return result
end

-- ============================================================
-- module: core.util
-- ============================================================
__define("core.util", function()
-- Core helpers: safe reads, rounding, naming, hashing.
local M = {}

local function safeCall(fn, default)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return default
end

function M.safeGet(inst, prop, default)
    local ok, value = pcall(function()
        return inst[prop]
    end)
    if ok and value ~= nil then
        return value
    end
    return default
end

function M.classOf(inst)
    return safeCall(function()
        return inst.ClassName
    end, "Unknown")
end

function M.nameOf(inst)
    return safeCall(function()
        return inst.Name
    end, "?")
end

function M.fullName(inst)
    return safeCall(function()
        return inst:GetFullName()
    end, M.nameOf(inst))
end

function M.childrenOf(inst)
    return safeCall(function()
        return inst:GetChildren()
    end, {})
end

function M.isa(inst, class)
    return safeCall(function()
        return inst:IsA(class)
    end, false) == true
end

function M.round(n, places)
    if type(n) ~= "number" or n ~= n then
        return 0
    end
    local mult = 10 ^ (places or 3)
    return math.floor(n * mult + 0.5) / mult
end

function M.trim(text, limit)
    if type(text) ~= "string" then
        return text
    end
    if #text <= limit then
        return text
    end
    return text:sub(1, limit) .. "...<trimmed " .. tostring(#text - limit) .. " chars>"
end

function M.hash(text)
    if type(text) ~= "string" then
        text = tostring(text)
    end
    local h = 2166136261
    for i = 1, #text do
        h = h + string.byte(text, i)
        h = h % 4294967296
        h = h * 16777619
        h = h % 4294967296
    end
    return string.format("%08x", h)
end

function M.safeFileName(fullPath, maxLen)
    local name = tostring(fullPath)
    name = name:gsub("[^%w%-_%.]", "_")
    name = name:gsub("_+", "_")
    local limit = maxLen or 100
    if #name > limit then
        name = name:sub(#name - limit + 1)
    end
    if name == "" then
        name = "unnamed"
    end
    return name
end

function M.countKeys(tbl)
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

function M.isoNow()
    return safeCall(function()
        return os.date("!%Y-%m-%dT%H:%M:%SZ")
    end, "unknown")
end

function M.stampNow()
    return safeCall(function()
        return os.date("%Y-%m-%dT%H-%M-%S")
    end, "run")
end

function M.typeOf(value)
    if typeof then
        return typeof(value)
    end
    return type(value)
end

function M.colorToTable(color)
    if M.typeOf(color) ~= "Color3" then
        return tostring(color)
    end
    local ok, r, g, b = pcall(function()
        return color.R, color.G, color.B
    end)
    if not ok then
        return "?"
    end
    return { M.round(r, 3), M.round(g, 3), M.round(b, 3) }
end

function M.vectorToTable(vec, places)
    if M.typeOf(vec) ~= "Vector3" then
        return tostring(vec)
    end
    local ok, x, y, z = pcall(function()
        return vec.X, vec.Y, vec.Z
    end)
    if not ok then
        return "?"
    end
    return { M.round(x, places or 3), M.round(y, places or 3), M.round(z, places or 3) }
end

return M
end)

-- ============================================================
-- module: core.json
-- ============================================================
__define("core.json", function()
-- Small dependency-free JSON encoder.
-- Handles nested tables, arrays, strings, numbers, booleans, nil.
-- Roblox datatypes are stringified through tostring(); Instances should be
-- converted by callers before they reach the encoder.
local M = {}

local ESCAPE = {
    ['"'] = '\\"',
    ["\\"] = "\\\\",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

local MAX_STRING = 262144
local MAX_DEPTH = 48

local function escape(text)
    local out = {}
    for i = 1, #text do
        local ch = text:sub(i, i)
        local byte = string.byte(ch)
        local mapped = ESCAPE[ch]
        if mapped then
            out[#out + 1] = mapped
        elseif byte < 32 then
            out[#out + 1] = string.format("\\u%04x", byte)
        else
            out[#out + 1] = ch
        end
    end
    return table.concat(out)
end

local function number(n)
    if n ~= n or n == math.huge or n == -math.huge then
        return "null"
    end
    if n == math.floor(n) and math.abs(n) < 1e15 then
        return string.format("%.0f", n)
    end
    return string.format("%.14g", n)
end

local function isArray(tbl)
    local count = 0
    for key in pairs(tbl) do
        if type(key) ~= "number" or key ~= math.floor(key) or key < 1 then
            return false, 0
        end
        count = count + 1
    end
    if count == 0 then
        return false, 0
    end
    for i = 1, count do
        if tbl[i] == nil then
            return false, 0
        end
    end
    return true, count
end

local function keyName(key)
    if type(key) == "string" then
        return key
    end
    return tostring(key)
end

local function value(v, depth, indent, seen, pretty)
    if v == nil then
        return "null"
    end
    local t = type(v)
    if t == "boolean" then
        return v and "true" or "false"
    end
    if t == "number" then
        return number(v)
    end
    if t == "string" then
        if #v > MAX_STRING then
            v = v:sub(1, MAX_STRING) .. "<trimmed>"
        end
        return '"' .. escape(v) .. '"'
    end
    if t ~= "table" then
        local ok, str = pcall(tostring, v)
        if not ok then
            str = "<unserializable>"
        end
        return '"' .. escape(str) .. '"'
    end
    if depth >= MAX_DEPTH then
        return '"<max-depth>"'
    end
    if seen[v] then
        return '"<cycle>"'
    end
    seen[v] = true

    local arr, count = isArray(v)
    local out
    local childIndent = pretty and (indent .. "  ") or ""

    if arr then
        if count == 0 then
            out = "[]"
        else
            local parts = {}
            for i = 1, count do
                parts[i] = value(v[i], depth + 1, childIndent, seen, pretty)
            end
            if pretty then
                out = "[\n" .. childIndent .. table.concat(parts, ",\n" .. childIndent) .. "\n" .. indent .. "]"
            else
                out = "[" .. table.concat(parts, ",") .. "]"
            end
        end
    else
        local keys = {}
        for key in pairs(v) do
            keys[#keys + 1] = key
        end
        table.sort(keys, function(a, b)
            return keyName(a) < keyName(b)
        end)
        if #keys == 0 then
            out = "{}"
        else
            local parts = {}
            for i = 1, #keys do
                local key = keys[i]
                local encoded = value(v[key], depth + 1, childIndent, seen, pretty)
                local pair
                if pretty then
                    pair = '"' .. escape(keyName(key)) .. '": ' .. encoded
                else
                    pair = '"' .. escape(keyName(key)) .. '":' .. encoded
                end
                parts[i] = pair
            end
            if pretty then
                out = "{\n" .. childIndent .. table.concat(parts, ",\n" .. childIndent) .. "\n" .. indent .. "}"
            else
                out = "{" .. table.concat(parts, ",") .. "}"
            end
        end
    end

    seen[v] = nil
    return out
end

function M.encode(data, pretty)
    return value(data, 0, "", {}, pretty == true)
end

function M.line(data)
    return M.encode(data, false) .. "\n"
end

return M
end)

-- ============================================================
-- module: core.env
-- ============================================================
__define("core.env", function()
-- Executor capability detection. Every optional API is folded through pcall
-- so a missing function degrades instead of aborting the run.
local M = {}

local genv = _G
do
    local ok, value = pcall(function()
        if type(getgenv) == "function" then
            return getgenv()
        end
        return _G
    end)
    if ok and type(value) == "table" then
        genv = value
    end
end
M.genv = genv

local function lookup(name)
    local ok, value = pcall(function()
        return genv[name]
    end)
    if ok and type(value) == "function" then
        return value
    end
    ok, value = pcall(function()
        return _G[name]
    end)
    if ok and type(value) == "function" then
        return value
    end
    return nil
end

M.lookup = lookup

M.writefile = lookup("writefile")
M.readfile = lookup("readfile")
M.appendfile = lookup("appendfile")
M.isfolder = lookup("isfolder")
M.makefolder = lookup("makefolder")
M.delfile = lookup("delfile")
M.listfiles = lookup("listfiles")

M.getrawmetatable = lookup("getrawmetatable")
M.setreadonly = lookup("setreadonly")
M.hookmetamethod = lookup("hookmetamethod")
M.newcclosure = lookup("newcclosure")
M.getnamecallmethod = lookup("getnamecallmethod")
M.getscriptbytecode = lookup("getscriptbytecode")
M.decompile = lookup("decompile")
M.identifyexecutor = lookup("identifyexecutor")
M.setclipboard = lookup("setclipboard") or lookup("toclipboard")

M.executorName = "unknown"
M.executorVersion = ""
if M.identifyexecutor then
    local ok, name, version = pcall(M.identifyexecutor)
    if ok and name then
        M.executorName = tostring(name)
        M.executorVersion = tostring(version or "")
    end
end

local taskLib
do
    local ok, value = pcall(function()
        return task
    end)
    if ok and type(value) == "table" then
        taskLib = value
    end
end
M.task = taskLib

M.wait = (taskLib and taskLib.wait) or lookup("wait") or function() end
M.spawn = (taskLib and taskLib.spawn) or function(fn)
    local co = coroutine.create(fn)
    coroutine.resume(co)
    return co
end

M.tick = lookup("tick") or os.clock

local CAPABILITY_NAMES = {
    "writefile",
    "readfile",
    "appendfile",
    "isfolder",
    "makefolder",
    "delfile",
    "getrawmetatable",
    "setreadonly",
    "hookmetamethod",
    "newcclosure",
    "getnamecallmethod",
    "getscriptbytecode",
    "decompile",
    "setclipboard",
}

function M.capabilityList()
    local list = {}
    for i = 1, #CAPABILITY_NAMES do
        local name = CAPABILITY_NAMES[i]
        list[name] = lookup(name) ~= nil
    end
    return list
end

function M.httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    return nil
end

return M
end)

-- ============================================================
-- module: core.log
-- ============================================================
__define("core.log", function()
-- Leveled console logger with a small ring buffer for summaries.
local M = {}

M.level = 1

local history = {}
local MAX_HISTORY = 500

local function push(kind, message)
    local line = "[server-dumb][" .. kind .. "] " .. tostring(message)
    history[#history + 1] = line
    if #history > MAX_HISTORY then
        table.remove(history, 1)
    end
    if kind == "error" then
        warn(line)
    else
        print(line)
    end
end

function M.setLevel(level)
    if type(level) == "number" then
        M.level = level
    end
end

function M.info(message)
    if M.level >= 1 then
        push("info", message)
    end
end

function M.debug(message)
    if M.level >= 2 then
        push("debug", message)
    end
end

function M.warn(message)
    if M.level >= 1 then
        push("warn", message)
    end
end

function M.error(message)
    push("error", message)
end

function M.historyText()
    return table.concat(history, "\n")
end

return M
end)

-- ============================================================
-- module: core.sched
-- ============================================================
__define("core.sched", function()
-- Scheduler helpers: cooperative yields and sleeps.
local M = {}

local env = __require("core.env")

local counter = 0

function M.wait(seconds)
    if type(seconds) == "number" and seconds > 0 then
        env.wait(seconds)
    else
        env.wait()
    end
end

function M.maybeYield(step)
    counter = counter + 1
    local limit = step or 500
    if counter >= limit then
        counter = 0
        env.wait()
    end
end

function M.spawn(fn)
    return env.spawn(fn)
end

return M
end)

-- ============================================================
-- module: core.fs
-- ============================================================
__define("core.fs", function()
-- Filesystem layer. Uses executor file APIs when present and degrades to
-- console reporting when they are not.
local M = {}

local env = __require("core.env")
local log = __require("core.log")

M.writeSupport = env.writefile ~= nil
M.folderSupport = env.isfolder ~= nil and env.makefolder ~= nil

local made = {}
local warned = {}

local function normalize(path)
    return tostring(path):gsub("\\", "/")
end

function M.parentOf(path)
    return normalize(path):match("^(.*)/[^/]+$")
end

function M.mkdir(path)
    path = normalize(path)
    if path == "" then
        return false
    end
    if made[path] then
        return true
    end
    local ok = true
    local built = ""
    for part in path:gmatch("[^/]+") do
        if built == "" then
            built = part
        else
            built = built .. "/" .. part
        end
        local exists = false
        if env.isfolder then
            local pok, value = pcall(env.isfolder, built)
            exists = pok and value == true
        end
        if not exists then
            if env.makefolder then
                local pok = pcall(env.makefolder, built)
                if not pok then
                    ok = false
                end
            else
                ok = false
            end
        end
    end
    made[path] = ok
    return ok
end

local function fallback(path, content)
    if warned[path] then
        return
    end
    warned[path] = true
    local size = #tostring(content or "")
    log.warn("no writefile: skipped " .. tostring(path) .. " (" .. tostring(size) .. " bytes)")
end

function M.write(path, content)
    path = normalize(path)
    content = tostring(content or "")
    if not M.writeSupport then
        fallback(path, content)
        return false, "writefile unavailable"
    end
    local parent = M.parentOf(path)
    if parent then
        M.mkdir(parent)
    end
    local ok, err = pcall(env.writefile, path, content)
    if not ok then
        log.error("write failed: " .. path .. " -> " .. tostring(err))
        return false, err
    end
    return true
end

function M.append(path, content)
    path = normalize(path)
    content = tostring(content or "")
    if not M.writeSupport then
        fallback(path, content)
        return false, "writefile unavailable"
    end
    local parent = M.parentOf(path)
    if parent then
        M.mkdir(parent)
    end
    if env.appendfile then
        local ok, err = pcall(env.appendfile, path, content)
        if ok then
            return true
        end
        log.warn("append failed: " .. path .. " -> " .. tostring(err))
    end
    local existing = ""
    if env.readfile then
        local ok, data = pcall(env.readfile, path)
        if ok and type(data) == "string" then
            existing = data
        end
    end
    return M.write(path, existing .. content)
end

function M.read(path)
    path = normalize(path)
    if not env.readfile then
        return nil
    end
    local ok, data = pcall(env.readfile, path)
    if ok and type(data) == "string" then
        return data
    end
    return nil
end

function M.exists(path)
    path = normalize(path)
    if not env.readfile then
        return false
    end
    local ok, data = pcall(env.readfile, path)
    return ok and type(data) == "string"
end

return M
end)

-- ============================================================
-- module: services.refs
-- ============================================================
__define("services.refs", function()
-- Service references resolved once and guarded. Server-only services are
-- intentionally absent; they do not exist on the client.
local M = {}

local function service(name)
    local ok, value = pcall(function()
        return game:GetService(name)
    end)
    if ok then
        return value
    end
    return nil
end

M.Players = service("Players")
M.Workspace = service("Workspace")
M.ReplicatedStorage = service("ReplicatedStorage")
M.ReplicatedFirst = service("ReplicatedFirst")
M.Lighting = service("Lighting")
M.CollectionService = service("CollectionService")
M.SoundService = service("SoundService")
M.HttpService = service("HttpService")
M.RunService = service("RunService")
M.Teams = service("Teams")

return M
end)

-- ============================================================
-- module: services.meta
-- ============================================================
__define("services.meta", function()
-- Identity and environment metadata for the current place.
local M = {}

local refs = __require("services.refs")
local util = __require("core.util")

function M.collect()
    local Players = refs.Players
    local Workspace = refs.Workspace
    local playerCount = 0
    local maxPlayers = 0
    local localPlayer = {}

    if Players then
        local ok, list = pcall(function()
            return Players:GetPlayers()
        end)
        if ok and type(list) == "table" then
            playerCount = #list
        end
        maxPlayers = util.safeGet(Players, "MaxPlayers", 0)
        local lp = Players.LocalPlayer
        if lp then
            localPlayer = {
                name = util.safeGet(lp, "Name", "?"),
                display_name = util.safeGet(lp, "DisplayName", "?"),
                user_id = util.safeGet(lp, "UserId", 0),
            }
        end
    end

    local camera = nil
    if Workspace then
        camera = util.safeGet(Workspace, "CurrentCamera", nil)
    end

    local cameraPosition = nil
    if camera then
        local cf = util.safeGet(camera, "CFrame", nil)
        if cf then
            cameraPosition = util.vectorToTable(util.safeGet(cf, "Position", nil))
        end
    end

    return {
        place_id = util.safeGet(game, "PlaceId", 0),
        game_id = util.safeGet(game, "GameId", 0),
        job_id = util.safeGet(game, "JobId", ""),
        place_version = util.safeGet(game, "PlaceVersion", 0),
        creator_id = util.safeGet(game, "CreatorId", 0),
        creator_type = tostring(util.safeGet(game, "CreatorType", "Unknown")),
        player_count = playerCount,
        max_players = maxPlayers,
        local_player = localPlayer,
        streaming_enabled = util.safeGet(Workspace or {}, "StreamingEnabled", false),
        gravity = util.vectorToTable(util.safeGet(Workspace or {}, "Gravity", nil)),
        camera_position = cameraPosition,
    }
end

return M
end)

-- ============================================================
-- module: config
-- ============================================================
__define("config", function()
-- Version and default configuration for server-dumb.
local M = {}

M.name = "server-dumb"
M.version = "1.1.0"
M.schema = 1

M.defaults = {
    base = "server-dumb",
    menu = true,
    capture_interval = 1,
    capture_rescan = 20,
    capture_autosave = 30,
    capture_max_parts = 120000,
    capture_spy = true,
    capture_landmark_roots = { "SummitKitSistem" },
    export_on_stop = true,
    max_instances = 250000,
    max_depth = 64,
    max_parts = 60000,
    max_scripts = 250,
    max_attrs = 20000,
    max_assets = 5000,
    yield_every = 500,
    stream_passes = nil,
    spy = false,
    spy_seconds = 0,
    probe = false,
    verbose = false,
    plugin_url = nil,
    collect = {
        tree = true,
        parts = true,
        scripts = true,
        attrs = true,
        assets = true,
        players = true,
        lighting = true,
        remotes = true,
    },
}

return M
end)

-- ============================================================
-- module: collectors.tree
-- ============================================================
__define("collectors.tree", function()
-- Iterative instance tree walk. Produces a readable tree plus a flat node
-- list that every other collector reuses, so the game is walked once.
local M = {}

local util = __require("core.util")
local sched = __require("core.sched")

function M.scan(root, cfg)
    local nodes = {}
    local lines = {}
    local maxInstances = cfg.max_instances or 250000
    local maxDepth = cfg.max_depth or 64
    local counts = { instances = 0, truncated = false }
    local stack = { { inst = root, depth = 0, prefix = "" } }

    while #stack > 0 do
        local entry = table.remove(stack)
        local inst = entry.inst

        if counts.instances >= maxInstances then
            counts.truncated = true
            break
        end

        counts.instances = counts.instances + 1
        nodes[#nodes + 1] = inst
        lines[#lines + 1] = entry.prefix .. util.nameOf(inst) .. " [" .. util.classOf(inst) .. "]"

        local children = util.childrenOf(inst)
        if entry.depth < maxDepth then
            local nextPrefix = entry.prefix .. "  "
            for i = #children, 1, -1 do
                stack[#stack + 1] = {
                    inst = children[i],
                    depth = entry.depth + 1,
                    prefix = nextPrefix,
                }
            end
        elseif #children > 0 then
            counts.truncated = true
        end

        sched.maybeYield(cfg.yield_every)
    end

    return {
        nodes = nodes,
        lines = lines,
        counts = counts,
    }
end

return M
end)

-- ============================================================
-- module: collectors.parts
-- ============================================================
__define("collectors.parts", function()
-- BasePart geometry snapshot. One record per part, rounded numbers.
local M = {}

local util = __require("core.util")
local sched = __require("core.sched")

local function readCFrame(inst)
    local ok, cf = pcall(function()
        return inst.CFrame
    end)
    if not ok or util.typeOf(cf) ~= "CFrame" then
        return { 0, 0, 0 }, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
    end
    local okc, x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = pcall(function()
        return cf:GetComponents()
    end)
    if not okc or type(x) ~= "number" then
        return { 0, 0, 0 }, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
    end
    return {
        util.round(x),
        util.round(y),
        util.round(z),
    }, {
        util.round(r00, 4),
        util.round(r01, 4),
        util.round(r02, 4),
        util.round(r10, 4),
        util.round(r11, 4),
        util.round(r12, 4),
        util.round(r20, 4),
        util.round(r21, 4),
        util.round(r22, 4),
    }
end

function M.snapshot(inst)
    local class = util.classOf(inst)
    if class == "Terrain" or not util.isa(inst, "BasePart") then
        return nil
    end
    local pos, rot = readCFrame(inst)
    local size = util.safeGet(inst, "Size", nil)
    local color = util.safeGet(inst, "Color", nil)
    return {
        path = util.fullName(inst),
        name = util.nameOf(inst),
        class = class,
        pos = pos,
        rot = rot,
        size = util.vectorToTable(size),
        transparency = util.round(util.safeGet(inst, "Transparency", 0), 3),
        can_collide = util.safeGet(inst, "CanCollide", true) == true,
        anchored = util.safeGet(inst, "Anchored", false) == true,
        material = tostring(util.safeGet(inst, "Material", "Unknown")),
        color = util.colorToTable(color),
        shape = tostring(util.safeGet(inst, "Shape", "")),
    }
end

function M.collect(nodes, cfg)
    local out = {}
    local truncated = false
    local maxParts = cfg.max_parts or 60000

    for i = 1, #nodes do
        local inst = nodes[i]
        local record = M.snapshot(inst)
        if record then
            if #out >= maxParts then
                truncated = true
                break
            end
            out[#out + 1] = record
        end
        sched.maybeYield(cfg.yield_every)
    end

    return out, truncated
end

return M
end)

-- ============================================================
-- module: collectors.scripts
-- ============================================================
__define("collectors.scripts", function()
-- Script inventory. Reads Source when the executor exposes it, otherwise tries
-- bytecode and a decompiler when available. Missing source is recorded, never
-- invented.
local M = {}

local util = __require("core.util")
local env = __require("core.env")
local sched = __require("core.sched")

local SCRIPT_CLASSES = {
    Script = true,
    LocalScript = true,
    ModuleScript = true,
}

local function readSource(inst)
    local ok, source = pcall(function()
        return inst.Source
    end)
    if ok and type(source) == "string" and #source > 0 then
        return source, "source"
    end
    return nil, nil
end

local function readBytecode(inst)
    if not env.getscriptbytecode then
        return nil, nil
    end
    local ok, bytecode = pcall(env.getscriptbytecode, inst)
    if not ok or type(bytecode) ~= "string" or #bytecode == 0 then
        return nil, nil
    end
    if env.decompile then
        local okd, decompiled = pcall(env.decompile, bytecode)
        if okd and type(decompiled) == "string" and #decompiled > 0 then
            return decompiled, "decompile", #bytecode
        end
    end
    return nil, "bytecode", #bytecode
end

function M.collect(nodes, cfg)
    local out = {}
    local truncated = false
    local maxScripts = cfg.max_scripts or 250

    for i = 1, #nodes do
        local inst = nodes[i]
        local class = util.classOf(inst)
        if SCRIPT_CLASSES[class] then
            if #out >= maxScripts then
                truncated = true
                break
            end
            local entry = {
                path = util.fullName(inst),
                name = util.nameOf(inst),
                class = class,
            }
            local source, via = readSource(inst)
            if source then
                entry.source = source
                entry.via = via
            else
                local decoded, fallbackVia, bytes = readBytecode(inst)
                if decoded then
                    entry.source = decoded
                    entry.via = fallbackVia
                    entry.bytes = bytes
                else
                    entry.note = "source unavailable"
                    entry.via = fallbackVia
                    entry.bytes = bytes
                end
            end
            out[#out + 1] = entry
        end
        sched.maybeYield(cfg.yield_every)
    end

    return out, truncated
end

return M
end)

-- ============================================================
-- module: collectors.attrs
-- ============================================================
__define("collectors.attrs", function()
-- Attributes and CollectionService tags, only for instances that have them.
local M = {}

local refs = __require("services.refs")
local util = __require("core.util")
local sched = __require("core.sched")

function M.collect(nodes, cfg)
    local out = {}
    local truncated = false
    local maxItems = cfg.max_attrs or 20000
    local collection = refs.CollectionService

    for i = 1, #nodes do
        local inst = nodes[i]
        local attrs = nil
        local okAttrs = pcall(function()
            attrs = inst:GetAttributes()
        end)
        local tags = {}
        if collection then
            pcall(function()
                tags = collection:GetTags(inst)
            end)
        end

        local hasAttrs = okAttrs and type(attrs) == "table" and next(attrs) ~= nil
        local hasTags = type(tags) == "table" and #tags > 0

        if hasAttrs or hasTags then
            if #out >= maxItems then
                truncated = true
                break
            end
            local record = {
                path = util.fullName(inst),
                class = util.classOf(inst),
            }
            if hasAttrs then
                record.attributes = attrs
            end
            if hasTags then
                record.tags = tags
            end
            out[#out + 1] = record
        end

        sched.maybeYield(cfg.yield_every)
    end

    return out, truncated
end

return M
end)

-- ============================================================
-- module: collectors.assets
-- ============================================================
__define("collectors.assets", function()
-- Asset ID sweep across common replicated classes.
local M = {}

local util = __require("core.util")
local sched = __require("core.sched")

local PROPERTIES = {
    Sound = { "SoundId" },
    Decal = { "Texture" },
    Texture = { "Texture" },
    MeshPart = { "MeshId", "TextureID" },
    SpecialMesh = { "MeshId", "TextureId" },
    Animation = { "AnimationId" },
    ImageLabel = { "Image" },
    ImageButton = { "Image" },
    SurfaceAppearance = { "ColorMap", "NormalMap", "MetalnessMap", "RoughnessMap" },
    ParticleEmitter = { "Texture" },
    Trail = { "Texture" },
    Beam = { "Texture" },
    Sky = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" },
}

local function extractId(raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local id = raw:match("%d+")
    return id
end

function M.collect(nodes, cfg)
    local out = {}
    local truncated = false
    local maxAssets = cfg.max_assets or 5000
    local seen = {}

    for i = 1, #nodes do
        local inst = nodes[i]
        local class = util.classOf(inst)
        local props = PROPERTIES[class]
        if props then
            for p = 1, #props do
                local prop = props[p]
                local raw = util.safeGet(inst, prop, nil)
                if type(raw) == "string" and raw ~= "" then
                    local id = extractId(raw)
                    local key = tostring(id or raw)
                    if not seen[key] then
                        seen[key] = true
                        if #out >= maxAssets then
                            truncated = true
                            break
                        end
                        out[#out + 1] = {
                            id = id,
                            raw = raw,
                            class = class,
                            property = prop,
                            path = util.fullName(inst),
                        }
                    end
                end
            end
            if truncated then
                break
            end
        end
        sched.maybeYield(cfg.yield_every)
    end

    return out, truncated
end

return M
end)

-- ============================================================
-- module: collectors.players
-- ============================================================
__define("collectors.players", function()
-- Snapshot of every player currently replicated to this client.
local M = {}

local refs = __require("services.refs")
local util = __require("core.util")

function M.collect()
    local Players = refs.Players
    if not Players then
        return {}
    end

    local out = {}
    local ok, list = pcall(function()
        return Players:GetPlayers()
    end)
    if not ok or type(list) ~= "table" then
        return out
    end

    for i = 1, #list do
        local player = list[i]
        local record = {
            name = util.safeGet(player, "Name", "?"),
            display_name = util.safeGet(player, "DisplayName", "?"),
            user_id = util.safeGet(player, "UserId", 0),
            is_local = player == Players.LocalPlayer,
        }

        local team = util.safeGet(player, "Team", nil)
        if team then
            record.team = util.safeGet(team, "Name", "?")
        end

        local char = util.safeGet(player, "Character", nil)
        if char then
            local hum = nil
            local root = nil
            pcall(function()
                hum = char:FindFirstChildOfClass("Humanoid")
                root = char:FindFirstChild("HumanoidRootPart")
            end)
            if hum then
                record.health = util.round(util.safeGet(hum, "Health", 0), 1)
                record.max_health = util.round(util.safeGet(hum, "MaxHealth", 0), 1)
                record.walkspeed = util.round(util.safeGet(hum, "WalkSpeed", 0), 1)
                record.jump_power = util.round(util.safeGet(hum, "JumpPower", 0), 1)
                record.hip_height = util.round(util.safeGet(hum, "HipHeight", 0), 1)
            end
            if root then
                record.position = util.vectorToTable(util.safeGet(root, "Position", nil))
            end
        end

        pcall(function()
            local ping = player:GetNetworkPing()
            if type(ping) == "number" then
                record.ping_ms = util.round(ping * 1000, 1)
            end
        end)

        out[#out + 1] = record
    end

    return out
end

return M
end)

-- ============================================================
-- module: collectors.lighting
-- ============================================================
__define("collectors.lighting", function()
-- Lighting, atmosphere, and sky snapshot for visual modules.
local M = {}

local refs = __require("services.refs")
local util = __require("core.util")

local LIGHTING_PROPS = {
    "Ambient",
    "OutdoorAmbient",
    "Brightness",
    "ClockTime",
    "GeographicLatitude",
    "GlobalShadows",
    "FogColor",
    "FogStart",
    "FogEnd",
    "EnvironmentDiffuseScale",
    "EnvironmentSpecularScale",
    "ExposureCompensation",
    "ShadowSoftness",
}

local ATMOSPHERE_PROPS = {
    "Density",
    "Offset",
    "Color",
    "Decay",
    "Glare",
    "Haze",
}

local function snapshot(inst, props)
    local out = {}
    for i = 1, #props do
        local prop = props[i]
        local raw = util.safeGet(inst, prop, nil)
        if util.typeOf(raw) == "Color3" then
            out[prop] = util.colorToTable(raw)
        elseif util.typeOf(raw) == "Vector3" then
            out[prop] = util.vectorToTable(raw)
        else
            out[prop] = raw
        end
    end
    return out
end

function M.collect()
    local Lighting = refs.Lighting
    if not Lighting then
        return {}
    end

    local out = {
        properties = snapshot(Lighting, LIGHTING_PROPS),
    }

    local atmosphere = nil
    local sky = nil
    pcall(function()
        atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
        sky = Lighting:FindFirstChildOfClass("Sky")
    end)
    if atmosphere then
        out.atmosphere = snapshot(atmosphere, ATMOSPHERE_PROPS)
    end
    if sky then
        out.sky = snapshot(sky, { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "StarCount", "SunAngularSize", "MoonAngularSize" })
    end

    return out
end

return M
end)

-- ============================================================
-- module: collectors.remotes
-- ============================================================
__define("collectors.remotes", function()
-- Static registry of network-facing remotes reachable from the client.
local M = {}

local util = __require("core.util")

local REMOTE_CLASSES = {
    RemoteEvent = true,
    RemoteFunction = true,
    UnreliableRemoteEvent = true,
}

function M.collect(nodes)
    local out = {}
    local truncated = false
    local maxItems = 20000

    for i = 1, #nodes do
        local inst = nodes[i]
        local class = util.classOf(inst)
        if REMOTE_CLASSES[class] then
            if #out >= maxItems then
                truncated = true
                break
            end
            local parent = util.safeGet(inst, "Parent", nil)
            out[#out + 1] = {
                path = util.fullName(inst),
                name = util.nameOf(inst),
                class = class,
                parent_path = parent and util.fullName(parent) or nil,
                parent_class = parent and util.classOf(parent) or nil,
            }
        end
    end

    return out, truncated
end

return M
end)

-- ============================================================
-- module: spy.remote_spy
-- ============================================================
__define("spy.remote_spy", function()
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
    generating = false,
    lastKey = nil,
    lastKeyAt = 0,
    dropped = 0,
    batches = 0,
}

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

    state.buffer[#state.buffer + 1] = json.encode({
        t = now,
        remote = path,
        class = util.classOf(remote),
        method = method,
        caller = caller,
        args = args,
    }, false)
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

return M
end)

-- ============================================================
-- module: spy.probe
-- ============================================================
__define("spy.probe", function()
-- Behavior probes. Opt-in only: these move the local character and can trip
-- a server-side anti-cheat. Every change is restored before returning.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local util = __require("core.util")

local function waitForCharacter(timeout)
    local Players = refs.Players
    if not Players then
        return nil
    end
    local player = Players.LocalPlayer
    if not player then
        return nil
    end
    local deadline = os.clock() + (timeout or 5)
    while os.clock() < deadline do
        local char = player.Character
        if char and char:FindFirstChildOfClass("Humanoid") then
            return char
        end
        env.wait(0.1)
    end
    return player.Character
end

local function readNumber(inst, prop, fallback)
    local value = util.safeGet(inst, prop, fallback)
    if type(value) == "number" then
        return value
    end
    return fallback
end

function M.run(cfg)
    local results = {
        tests = {},
        notes = {},
        started_at = util.isoNow(),
    }
    local char = waitForCharacter(5)
    if not char then
        results.error = "local character not found"
        return results
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then
        results.error = "local humanoid not found"
        return results
    end

    local baseSpeed = readNumber(hum, "WalkSpeed", 16)
    hum.WalkSpeed = baseSpeed + 40
    env.wait(1.2)
    local readSpeed = readNumber(hum, "WalkSpeed", baseSpeed)
    hum.WalkSpeed = baseSpeed
    results.tests.speed = {
        base = baseSpeed,
        set = baseSpeed + 40,
        read = readSpeed,
        snapped = math.abs(readSpeed - baseSpeed) < 0.01,
    }

    local okJump = pcall(function()
        local basePower = readNumber(hum, "JumpPower", 50)
        hum.JumpPower = basePower + 50
        env.wait(0.8)
        local readPower = readNumber(hum, "JumpPower", basePower)
        hum.JumpPower = basePower
        results.tests.jump = {
            base = basePower,
            set = basePower + 50,
            read = readPower,
            snapped = math.abs(readPower - basePower) < 0.01,
        }
    end)
    if not okJump then
        results.notes[#results.notes + 1] = "jump probe skipped"
    end

    local root = nil
    pcall(function()
        root = char:FindFirstChild("HumanoidRootPart")
    end)
    if root then
        local origin = nil
        pcall(function()
            origin = root.CFrame
        end)
        if origin then
            local teleports = {}
            local distances = { 5, 20, 60 }
            for i = 1, #distances do
                local distance = distances[i]
                local target = origin + Vector3.new(distance, 0, 0)
                pcall(function()
                    root.CFrame = target
                end)
                env.wait(0.6)
                local current = nil
                pcall(function()
                    current = root.Position
                end)
                local offset = 999
                if current then
                    offset = util.round((current - target.Position).Magnitude, 2)
                end
                teleports[#teleports + 1] = {
                    distance = distance,
                    offset = offset,
                    held = offset < 1.0,
                }
                pcall(function()
                    root.CFrame = origin
                end)
                env.wait(0.3)
            end
            results.tests.teleport = teleports
        end
    else
        results.notes[#results.notes + 1] = "no HumanoidRootPart; teleport probe skipped"
    end

    results.finished_at = util.isoNow()
    return results
end

return M
end)

-- ============================================================
-- module: export.writer
-- ============================================================
__define("export.writer", function()
-- Output layout and file writing.
local M = {}

local fs = __require("core.fs")
local util = __require("core.util")
local json = __require("core.json")

function M.prepare(cfg)
    local base = cfg.base or "server-dumb"
    local stamp = util.stampNow()
    local root = string.format("%s/%s/%s", base, tostring(game.PlaceId), stamp)
    local paths = {
        base = base,
        root = root,
        scripts = root .. "/scripts",
        spy = root .. "/spy",
    }
    fs.mkdir(paths.root)
    fs.mkdir(paths.scripts)
    fs.mkdir(paths.spy)
    return paths
end

function M.writeText(path, text)
    return fs.write(path, text)
end

function M.writeJson(path, data, pretty)
    return fs.write(path, json.encode(data, pretty == true))
end

function M.writeScripts(entries, paths)
    local index = {}
    local used = {}

    for i = 1, #entries do
        local entry = entries[i]
        local base = util.safeFileName(entry.path, 90)
        local name = base
        local suffix = 1
        while used[name] do
            suffix = suffix + 1
            name = base .. "_" .. tostring(suffix)
        end
        used[name] = true

        local relative
        if entry.source then
            relative = "scripts/" .. name .. ".lua"
            fs.write(paths.root .. "/" .. relative, entry.source)
        else
            relative = "scripts/" .. name .. ".txt"
            local body = table.concat({
                "-- class: " .. tostring(entry.class),
                "-- path: " .. tostring(entry.path),
                "-- " .. tostring(entry.note or "source unavailable"),
                "-- bytecode bytes: " .. tostring(entry.bytes or 0),
            }, "\n") .. "\n"
            fs.write(paths.root .. "/" .. relative, body)
        end

        index[#index + 1] = {
            path = entry.path,
            class = entry.class,
            file = relative,
            via = entry.via,
            bytes = entry.bytes,
            note = entry.note,
        }
    end

    fs.write(paths.root .. "/scripts_index.json", json.encode(index, true))
    return index
end

return M
end)

-- ============================================================
-- module: export.report
-- ============================================================
__define("export.report", function()
-- Manifest and human-readable summary builders.
local M = {}

local util = __require("core.util")

function M.manifest(ctx, cfg, paths)
    return {
        tool = "server-dumb",
        label = "replicated-dump",
        schema = cfg.schema or 1,
        version = cfg.version or "unknown",
        generated_at = util.isoNow(),
        place = ctx.meta,
        executor = ctx.executor,
        capabilities = ctx.capabilities,
        counts = ctx.counts,
        truncation = ctx.truncated,
        errors = ctx.errors,
        output = paths and paths.root or nil,
    }
end

local function countLine(label, value)
    return string.format("| %s | %s |", label, tostring(value))
end

function M.summary(ctx, cfg, paths)
    local lines = {}
    local function add(text)
        lines[#lines + 1] = text
    end

    add("# server-dumb summary")
    add("")
    add("Label: replicated-dump (client-visible data only; server-only services are not reachable).")
    add("")
    add("## Identity")
    add("")
    add("| field | value |")
    add("| --- | --- |")
    add(countLine("place_id", ctx.meta and ctx.meta.place_id))
    add(countLine("game_id", ctx.meta and ctx.meta.game_id))
    add(countLine("job_id", ctx.meta and ctx.meta.job_id))
    add(countLine("place_version", ctx.meta and ctx.meta.place_version))
    add(countLine("streaming_enabled", ctx.meta and ctx.meta.streaming_enabled))
    add(countLine("player_count", ctx.meta and ctx.meta.player_count))
    add("")
    add("## Executor")
    add("")
    add("| field | value |")
    add("| --- | --- |")
    add(countLine("name", ctx.executor and ctx.executor.name))
    add(countLine("version", ctx.executor and ctx.executor.version))
    add("")
    add("## Counts")
    add("")
    add("| item | count |")
    add("| --- | --- |")
    add(countLine("instances", ctx.counts.instances))
    add(countLine("parts", ctx.counts.parts))
    add(countLine("scripts", ctx.counts.scripts))
    add(countLine("attributes/tags", ctx.counts.attrs))
    add(countLine("assets", ctx.counts.assets))
    add(countLine("players", ctx.counts.players))
    add(countLine("remotes", ctx.counts.remotes))
    add("")

    local truncated = {}
    for key, value in pairs(ctx.truncated) do
        if value then
            truncated[#truncated + 1] = tostring(key)
        end
    end
    if #truncated > 0 then
        add("## Truncation")
        add("")
        add("Caps hit: " .. table.concat(truncated, ", ") .. ". Raise the matching limit in config and rerun.")
        add("")
    end

    if ctx.errors and #ctx.errors > 0 then
        add("## Errors")
        add("")
        for i = 1, #ctx.errors do
            local item = ctx.errors[i]
            add("- " .. tostring(item.stage) .. ": " .. tostring(item.error))
        end
        add("")
    end

    add("## Output")
    add("")
    add("Root: `" .. tostring(paths and paths.root or "unavailable") .. "`")
    add("")
    add("- `meta.json`, `manifest.json`: identity and run metadata")
    add("- `tree.txt`: readable instance tree")
    add("- `parts.json`: BasePart geometry")
    add("- `remotes.json`: static remote registry")
    add("- `assets.json`: asset IDs")
    add("- `attrs.json`: attributes and tags")
    add("- `players.json`: player snapshot")
    add("- `lighting.json`: lighting and atmosphere")
    add("- `scripts/`: recovered source or bytecode notes")
    add("- `spy/remotes.jsonl`: live remote calls when spy is enabled")
    add("- `probes.json`: behavior probe results when enabled")
    add("")
    add("## Next moves")
    add("")
    add("- Set `spy = true` in config and replay interactions to capture remote shapes.")
    add("- Set `probe = true` only when a kick is acceptable; probes move the character.")
    add("- For streaming maps, set `stream_passes` to 2 or 3 and walk the map between passes.")
    add("- Write a plugin per PlaceId to extract game-specific leaks from the dump.")
    add("")

    return table.concat(lines, "\n")
end

return M
end)

-- ============================================================
-- module: capture.session
-- ============================================================
__define("capture.session", function()
-- Continuous capture session for streaming maps.
-- Records parts as they stream in while the player moves, tracks checkpoints,
-- keeps a live snapshot, and exports everything when the session is stopped.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local fs = __require("core.fs")
local log = __require("core.log")
local sched = __require("core.sched")
local util = __require("core.util")
local parts = __require("collectors.parts")
local players = __require("collectors.players")
local remotes = __require("collectors.remotes")
local metaModule = __require("services.meta")
local spy = __require("spy.remote_spy")
local writer = __require("export.writer")

local DEFAULT_LANDMARKS = { "SummitKitSistem" }

local state = {
    active = false,
    cfg = nil,
    paths = nil,
    startedAt = 0,
    partMap = {},
    seenInst = setmetatable({}, { __mode = "k" }),
    parts = {},
    checkpoints = {},
    landmarks = {},
    playerSnapshot = {},
    playerNames = {},
    remoteList = {},
    scans = 0,
    lastAutosave = 0,
    lastPlayers = 0,
    lastRescan = 0,
    truncated = false,
    exportedRoot = nil,
    conn = nil,
    landmarkSet = nil,
    scanning = false,
}

local function now()
    local ok, value = pcall(env.tick)
    if ok and type(value) == "number" then
        return value
    end
    return os.time()
end

local function ensureFolders(cfg)
    local base = (cfg and cfg.base) or "server-dumb"
    local baseRoot = base .. "/" .. tostring(game.PlaceId) .. "/" .. util.stampNow()
    local root = baseRoot
    local suffix = 1
    while env.isfolder do
        local ok, exists = pcall(env.isfolder, root)
        if not ok or exists ~= true then
            break
        end
        suffix = suffix + 1
        root = baseRoot .. "-" .. tostring(suffix)
    end
    local paths = {
        root = root,
        live = root .. "/live",
        spy = root .. "/spy",
    }
    fs.mkdir(paths.root)
    fs.mkdir(paths.live)
    fs.mkdir(paths.spy)
    return paths
end

local function resetData()
    state.partMap = {}
    state.seenInst = setmetatable({}, { __mode = "k" })
    state.parts = {}
    state.checkpoints = {}
    state.landmarks = {}
    state.playerSnapshot = {}
    state.remoteList = {}
    state.scans = 0
    state.lastAutosave = 0
    state.lastPlayers = 0
    state.lastRescan = 0
    state.truncated = false
    state.exportedRoot = nil
    state.scanning = false
    state.startedAt = now()
end

local function refreshPlayers()
    local set = {}
    local Players = refs.Players
    if Players then
        local ok, list = pcall(function()
            return Players:GetPlayers()
        end)
        if ok and type(list) == "table" then
            for i = 1, #list do
                set[list[i].Name] = true
            end
        end
    end
    state.playerNames = set
    return set
end

local function isPlayerPart(path)
    local top = path:match("^Workspace%.([^%.]+)%.")
    return top ~= nil and state.playerNames[top] == true
end

local function landmarkSet(cfg)
    local set = {}
    local roots = (cfg and cfg.capture_landmark_roots) or DEFAULT_LANDMARKS
    if type(roots) ~= "table" then
        roots = DEFAULT_LANDMARKS
    end
    for i = 1, #roots do
        set[tostring(roots[i])] = true
    end
    return set
end

local function topName(inst)
    local Workspace = refs.Workspace
    local current = inst
    while current do
        local parent = current.Parent
        if not parent or parent == Workspace then
            return current.Name
        end
        current = parent
    end
    return nil
end

local function checkpointOrder(name)
    local text = tostring(name)
    local number = text:match("^CP%s*(%d+)$")
    if number then
        return tonumber(number)
    end
    number = text:match("^Checkpoint%s*(%d+)$")
    if number then
        return tonumber(number)
    end
    if text:lower() == "basecamp" then
        return 0
    end
    return nil
end

local function tpPosition(inst)
    local ok, child = pcall(function()
        return inst:FindFirstChild("TP")
    end)
    if ok and child and util.isa(child, "BasePart") then
        return util.vectorToTable(util.safeGet(child, "Position", nil))
    end
    return nil
end

local function recordCheckpoint(record, inst)
    local order = checkpointOrder(record.name)
    if not order then
        return
    end
    state.checkpoints[record.path] = {
        name = record.name,
        path = record.path,
        class = record.class,
        pos = record.pos,
        size = record.size,
        order = order,
        tp = tpPosition(inst),
    }
end

local function linkTp(record, inst)
    if tostring(record.name) ~= "TP" then
        return
    end
    local parent = inst.Parent
    if not parent or not util.isa(parent, "BasePart") then
        return
    end
    local entry = state.checkpoints[util.fullName(parent)]
    if entry then
        entry.tp = record.pos
    end
end

local function recordPart(inst)
    if state.seenInst[inst] then
        return false
    end
    state.seenInst[inst] = true
    if not util.isa(inst, "BasePart") then
        return false
    end

    local path = util.fullName(inst)
    if state.partMap[path] or isPlayerPart(path) then
        return false
    end

    local maxParts = (state.cfg and state.cfg.capture_max_parts) or 120000
    if #state.parts >= maxParts then
        state.truncated = true
        return false
    end

    local record = parts.snapshot(inst)
    if not record then
        return false
    end

    state.partMap[path] = true
    state.parts[#state.parts + 1] = record
    recordCheckpoint(record, inst)
    linkTp(record, inst)

    local top = topName(inst)
    if top and state.landmarkSet and state.landmarkSet[top] then
        state.landmarks[path] = record
    end
    return true
end

local function scanWorkspace()
    if state.scanning then
        return 0
    end
    state.scanning = true

    local ok, result = pcall(function()
        local Workspace = refs.Workspace
        if not Workspace then
            return 0
        end
        refreshPlayers()
        local okList, list = pcall(function()
            return Workspace:GetDescendants()
        end)
        if not okList or type(list) ~= "table" then
            return 0
        end

        local added = 0
        for i = 1, #list do
            if recordPart(list[i]) then
                added = added + 1
            end
            sched.maybeYield(800)
        end
        state.scans = state.scans + 1
        state.lastRescan = now()
        return added
    end)

    state.scanning = false
    if not ok then
        log.warn("scan failed: " .. tostring(result))
        return 0
    end
    return result or 0
end

local function onDescendantAdded(inst)
    if not state.active then
        return
    end
    pcall(recordPart, inst)
end

local function collectRemotes()
    local nodes = {}
    local roots = { refs.ReplicatedStorage, refs.ReplicatedFirst }
    local Players = refs.Players
    if Players and Players.LocalPlayer then
        roots[#roots + 1] = Players.LocalPlayer
    end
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
    local ok, list = pcall(remotes.collect, nodes)
    if ok and type(list) == "table" then
        state.remoteList = list
    end
end

local function scanPlayers()
    local ok, list = pcall(players.collect)
    if ok and type(list) == "table" then
        state.playerSnapshot = list
    end
end

local function counts()
    local checkpointCount = 0
    for _ in pairs(state.checkpoints) do
        checkpointCount = checkpointCount + 1
    end
    local landmarkCount = 0
    for _ in pairs(state.landmarks) do
        landmarkCount = landmarkCount + 1
    end
    return {
        parts = #state.parts,
        checkpoints = checkpointCount,
        landmarks = landmarkCount,
        players = #state.playerSnapshot,
        remotes = #state.remoteList,
        scans = state.scans,
        truncated = state.truncated,
    }
end

local function sortedCheckpoints()
    local list = {}
    for _, record in pairs(state.checkpoints) do
        list[#list + 1] = record
    end
    table.sort(list, function(a, b)
        local oa = checkpointOrder(a.name) or 9000
        local ob = checkpointOrder(b.name) or 9000
        if oa == ob then
            return tostring(a.name) < tostring(b.name)
        end
        return oa < ob
    end)
    return list
end

local function writeLive()
    if not state.paths then
        return
    end
    writer.writeJson(state.paths.live .. "/checkpoints.json", sortedCheckpoints(), true)
    writer.writeJson(state.paths.live .. "/counts.json", counts(), true)
    writer.writeJson(state.paths.live .. "/players.json", state.playerSnapshot, true)
end

local function summaryText()
    local lines = {}
    local function add(text)
        lines[#lines + 1] = text
    end

    local stats = counts()
    add("# server-dumb capture summary")
    add("")
    add("Generated: " .. util.isoNow())
    add("Place: " .. tostring(game.PlaceId) .. " | Game: " .. tostring(game.GameId))
    add("Label: replicated capture collected while the player moved.")
    add("")
    add("## Counts")
    add("")
    add("| item | count |")
    add("| --- | --- |")
    add("| parts | " .. tostring(stats.parts) .. " |")
    add("| checkpoints | " .. tostring(stats.checkpoints) .. " |")
    add("| landmarks | " .. tostring(stats.landmarks) .. " |")
    add("| players | " .. tostring(stats.players) .. " |")
    add("| remotes | " .. tostring(stats.remotes) .. " |")
    add("")

    if stats.truncated then
        add("Capture cap reached. Raise `capture_max_parts` and rerun for the tail.")
        add("")
    end

    add("## Checkpoints")
    add("")
    local checkpoints = sortedCheckpoints()
    if #checkpoints == 0 then
        add("No checkpoints captured. Start capture before climbing.")
    else
        add("| order | name | position | tp |")
        add("| --- | --- | --- | --- |")
        for i = 1, #checkpoints do
            local cp = checkpoints[i]
            local pos = cp.pos or { 0, 0, 0 }
            local tp = cp.tp or { 0, 0, 0 }
            add(string.format(
                "| %s | %s | %.1f, %.1f, %.1f | %.1f, %.1f, %.1f |",
                tostring(cp.order),
                tostring(cp.name),
                pos[1] or 0, pos[2] or 0, pos[3] or 0,
                tp[1] or 0, tp[2] or 0, tp[3] or 0
            ))
        end
    end

    add("")
    add("## Files")
    add("")
    add("- `captured_parts.json`: every streamed-in BasePart")
    add("- `captured_tree.txt`: readable path tree of captured parts")
    add("- `checkpoints.json`: checkpoint parts and TP offsets")
    add("- `landmarks.json`: parts under the configured landmark roots")
    add("- `players.json`: last player snapshot")
    add("- `remotes.json`: static remote registry")
    add("- `meta.json`: place identity")
    add("- `status.json`: capture stats")
    add("- `live/`: rolling checkpoint, count, and player snapshots")
    add("- `spy/remotes.jsonl`: remote calls captured during the run")
    add("")
    return table.concat(lines, "\n")
end

local function capturedTreeText()
    local sorted = {}
    for path in pairs(state.partMap) do
        sorted[#sorted + 1] = path
    end
    table.sort(sorted)

    local lines = {}
    local previous = {}
    for i = 1, #sorted do
        local segments = {}
        for segment in tostring(sorted[i]):gmatch("[^%.]+") do
            segments[#segments + 1] = segment
        end
        local common = 0
        while common < #previous and common < #segments and previous[common + 1] == segments[common + 1] do
            common = common + 1
        end
        for j = common + 1, #segments do
            lines[#lines + 1] = string.rep("  ", j - 1) .. segments[j]
        end
        previous = segments
    end
    return table.concat(lines, "\n")
end

function M.start(cfg)
    if state.active then
        return true, state.paths and state.paths.root or nil
    end
    if spy.isActive() then
        pcall(spy.stop)
    end
    if state.conn then
        pcall(function()
            state.conn:Disconnect()
        end)
        state.conn = nil
    end

    state.cfg = cfg or {}
    resetData()
    state.paths = ensureFolders(state.cfg)
    state.landmarkSet = landmarkSet(state.cfg)
    state.active = true

    if state.cfg.capture_spy ~= false then
        local okSpy, errSpy = M.startSpy(state.cfg)
        if not okSpy then
            log.warn("spy unavailable: " .. tostring(errSpy))
        end
    end

    refreshPlayers()
    scanWorkspace()
    collectRemotes()
    scanPlayers()

    pcall(writeLive)
    state.lastAutosave = now()
    state.lastPlayers = now()

    local Workspace = refs.Workspace
    if Workspace then
        local okConn, conn = pcall(function()
            return Workspace.DescendantAdded:Connect(onDescendantAdded)
        end)
        if okConn then
            state.conn = conn
        end
    end

    log.info("capture started: " .. tostring(state.paths.root))

    sched.spawn(function()
        while state.active do
            local stamp = now()
            if stamp - state.lastPlayers >= 3 then
                state.lastPlayers = stamp
                pcall(scanPlayers)
            end
            local rescan = (state.cfg and state.cfg.capture_rescan) or 20
            if stamp - state.lastRescan >= rescan then
                pcall(scanWorkspace)
            end
            local autosave = (state.cfg and state.cfg.capture_autosave) or 30
            if stamp - state.lastAutosave >= autosave then
                state.lastAutosave = stamp
                pcall(writeLive)
            end
            sched.wait((state.cfg and state.cfg.capture_interval) or 1)
        end
    end)

    return true, state.paths.root
end

function M.stop(cfg)
    if not state.active then
        return false
    end
    state.active = false
    if state.conn then
        pcall(function()
            state.conn:Disconnect()
        end)
        state.conn = nil
    end
    pcall(writeLive)
    pcall(M.stopSpy)
    log.info("capture stopped")

    local activeCfg = cfg or state.cfg or {}
    if activeCfg.export_on_stop == false then
        return true
    end
    return M.export(activeCfg)
end

function M.export(cfg)
    local activeCfg = cfg or state.cfg or {}
    if not state.paths then
        state.paths = ensureFolders(activeCfg)
        state.landmarkSet = landmarkSet(activeCfg)
    end

    local deadline = now() + 10
    while state.scanning and now() < deadline do
        sched.wait(0.1)
    end

    pcall(scanWorkspace)
    pcall(scanPlayers)
    pcall(spy.flushNow)

    local root = state.paths.root
    writer.writeJson(root .. "/captured_parts.json", state.parts, false)
    writer.writeText(root .. "/captured_tree.txt", capturedTreeText())
    writer.writeJson(root .. "/checkpoints.json", sortedCheckpoints(), true)
    writer.writeJson(root .. "/meta.json", metaModule.collect(), true)
    writer.writeJson(root .. "/players.json", state.playerSnapshot, true)
    writer.writeJson(root .. "/remotes.json", state.remoteList, false)

    local landmarkList = {}
    for _, record in pairs(state.landmarks) do
        landmarkList[#landmarkList + 1] = record
    end
    writer.writeJson(root .. "/landmarks.json", landmarkList, false)

    local stats = counts()
    stats.generated_at = util.isoNow()
    stats.spy = spy.stats()
    stats.root = root
    writer.writeJson(root .. "/status.json", stats, true)
    writer.writeText(root .. "/summary.md", summaryText())

    state.exportedRoot = root
    log.info("capture exported: " .. tostring(root) .. " | parts " .. tostring(stats.parts))
    return root, stats
end

function M.startSpy(cfg)
    if spy.isActive() then
        return true
    end
    state.cfg = state.cfg or cfg or {}
    if not state.paths then
        state.paths = ensureFolders(state.cfg)
    end
    local ok, err = spy.start(state.paths.spy .. "/remotes.jsonl")
    if not ok then
        return false, err
    end
    return true
end

function M.stopSpy()
    return spy.stop()
end

function M.isActive()
    return state.active
end

function M.stats()
    local stats = counts()
    return {
        active = state.active,
        parts = stats.parts,
        checkpoints = stats.checkpoints,
        landmarks = stats.landmarks,
        players = stats.players,
        remotes = stats.remotes,
        scans = stats.scans,
        truncated = stats.truncated,
        spy = spy.isActive(),
        root = state.paths and state.paths.root or nil,
        exported = state.exportedRoot,
    }
end

function M.paths()
    return state.paths
end

return M
end)

-- ============================================================
-- module: ui.menu
-- ============================================================
__define("ui.menu", function()
-- Minimal in-game menu for the capture session.
-- One window, three actions: start, stop and save, copy output path.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local log = __require("core.log")
local sched = __require("core.sched")
local capture = __require("capture.session")

local COLORS = {
    bg = Color3.fromRGB(20, 20, 24),
    panel = Color3.fromRGB(30, 30, 36),
    text = Color3.fromRGB(236, 236, 240),
    muted = Color3.fromRGB(155, 155, 165),
    accent = Color3.fromRGB(52, 168, 110),
    danger = Color3.fromRGB(168, 62, 62),
    button = Color3.fromRGB(46, 46, 54),
    line = Color3.fromRGB(58, 58, 68),
}

local state = {
    gui = nil,
    cfg = nil,
    status = nil,
    path = nil,
    start = nil,
    stop = nil,
    busy = false,
}

local function new(class, props, parent)
    local inst = Instance.new(class)
    for key, value in pairs(props or {}) do
        inst[key] = value
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

local function actionButton(parent, text, y, color, onClick)
    local button = new("TextButton", {
        Size = UDim2.new(1, -24, 0, 34),
        Position = UDim2.new(0, 12, 0, y),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        Text = text,
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 14,
        AutoButtonColor = true,
    }, parent)
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
    button.MouseButton1Click:Connect(function()
        local ok, err = pcall(onClick)
        if not ok then
            log.error("menu: " .. tostring(err))
        end
    end)
    return button
end

local function targetGui()
    local Players = refs.Players
    local player = Players and Players.LocalPlayer
    if player then
        local ok, gui = pcall(function()
            return player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui", 5)
        end)
        if ok and gui then
            return gui
        end
    end
    local ok, core = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and core then
        return core
    end
    return nil
end

local function refresh()
    if not state.gui or not state.status then
        return
    end
    if state.busy then
        return
    end

    local stats = capture.stats()
    state.status.Text = string.format(
        "parts %d  |  cp %d\nplayers %d  |  remotes %d\nspy %s  |  scans %d",
        stats.parts,
        stats.checkpoints,
        stats.players,
        stats.remotes,
        stats.spy and "ON" or "off",
        stats.scans
    )

    if stats.active then
        state.start.Text = "Capture running..."
        state.start.BackgroundColor3 = COLORS.button
    else
        state.start.Text = "Start capture"
        state.start.BackgroundColor3 = COLORS.accent
    end

    local path = stats.exported or stats.root
    if path then
        state.path.Text = (stats.exported and "saved: " or "live: ") .. path
        state.path.TextColor3 = stats.exported and COLORS.accent or COLORS.muted
    else
        state.path.Text = "no capture yet"
        state.path.TextColor3 = COLORS.muted
    end
end

function M.open(cfg)
    M.close()
    state.cfg = cfg or {}
    state.busy = false

    local parent = targetGui()
    if not parent then
        return false, "no PlayerGui or CoreGui"
    end

    local gui = new("ScreenGui", {
        Name = "server-dumb-menu",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 9999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, parent)

    local frame = new("Frame", {
        Name = "Main",
        Size = UDim2.new(0, 300, 0, 306),
        Position = UDim2.new(0, 24, 0, 24),
        BackgroundColor3 = COLORS.bg,
        BorderSizePixel = 0,
    }, gui)
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
    new("UIStroke", { Color = COLORS.line, Thickness = 1 }, frame)

    local header = new("Frame", {
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
    }, frame)
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, header)

    new("TextLabel", {
        Size = UDim2.new(1, -44, 1, 0),
        Position = UDim2.new(0, 12, 0, 0),
        BackgroundTransparency = 1,
        Text = "server-dumb  |  capture",
        TextColor3 = COLORS.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
    }, header)

    local close = new("TextButton", {
        Size = UDim2.new(0, 26, 0, 26),
        Position = UDim2.new(1, -30, 0, 4),
        BackgroundColor3 = COLORS.button,
        BorderSizePixel = 0,
        Text = "X",
        TextColor3 = COLORS.muted,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        AutoButtonColor = true,
    }, header)
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, close)

    local status = new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 62),
        Position = UDim2.new(0, 12, 0, 44),
        BackgroundTransparency = 1,
        Text = "parts 0  |  cp 0\nplayers 0  |  remotes 0\nspy off  |  scans 0",
        TextColor3 = COLORS.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        Font = Enum.Font.Code,
        TextSize = 13,
    }, frame)

    local start = actionButton(frame, "Start capture", 112, COLORS.accent, function()
        if state.busy then
            return
        end
        if capture.isActive() then
            log.info("menu: capture already running")
            return
        end
        state.busy = true
        state.status.Text = "starting capture..."
        sched.spawn(function()
            local called, ok, root = pcall(capture.start, state.cfg)
            state.busy = false
            if not called then
                log.error("menu: start crashed: " .. tostring(ok))
            elseif ok then
                log.info("menu: capture on -> " .. tostring(root))
            else
                log.warn("menu: start failed: " .. tostring(root))
            end
            refresh()
        end)
    end)

    local stop = actionButton(frame, "Stop & save", 152, COLORS.danger, function()
        if state.busy then
            return
        end
        if not capture.isActive() then
            log.info("menu: no active capture")
            return
        end
        state.busy = true
        state.status.Text = "saving capture..."
        sched.spawn(function()
            local called, root, stats = pcall(capture.stop, state.cfg)
            state.busy = false
            if not called then
                log.error("menu: save crashed: " .. tostring(root))
            elseif root then
                log.info("menu: saved -> " .. tostring(root) .. " | parts " .. tostring(stats and stats.parts or "?"))
            else
                log.warn("menu: save failed")
            end
            refresh()
        end)
    end)

    actionButton(frame, "Copy output path", 192, COLORS.button, function()
        local stats = capture.stats()
        local path = stats.exported or stats.root
        if not path then
            log.warn("menu: no path yet")
            return
        end
        if env.setclipboard then
            local ok = pcall(env.setclipboard, path)
            if ok then
                log.info("menu: path copied")
                return
            end
        end
        log.info("menu: path -> " .. path)
    end)

    new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 18),
        Position = UDim2.new(0, 12, 0, 234),
        BackgroundTransparency = 1,
        Text = "start -> climb to summit -> stop & save",
        TextColor3 = COLORS.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.Gotham,
        TextSize = 12,
    }, frame)

    local pathLabel = new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 46),
        Position = UDim2.new(0, 12, 0, 254),
        BackgroundTransparency = 1,
        Text = "no capture yet",
        TextColor3 = COLORS.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        Font = Enum.Font.Code,
        TextSize = 11,
    }, frame)

    local dragging = false
    local dragStart = nil
    local startPos = nil
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    header.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end)

    close.MouseButton1Click:Connect(function()
        M.close()
    end)

    state.gui = gui
    state.status = status
    state.path = pathLabel
    state.start = start
    state.stop = stop

    refresh()
    sched.spawn(function()
        while state.gui do
            pcall(refresh)
            sched.wait(1)
        end
    end)

    return true
end

function M.close()
    local gui = state.gui
    state.gui = nil
    state.status = nil
    state.path = nil
    state.start = nil
    state.stop = nil
    if gui then
        pcall(function()
            gui:Destroy()
        end)
    end
end

function M.isOpen()
    return state.gui ~= nil
end

return M
end)

-- ============================================================
-- module: init
-- ============================================================
__define("init", function()
-- Orchestrator. Runs every stage through pcall so one failure never kills
-- the whole dump.
local M = {}

local config = __require("config")
local env = __require("core.env")
local log = __require("core.log")
local util = __require("core.util")
local sched = __require("core.sched")
local fs = __require("core.fs")
local refs = __require("services.refs")
local metaModule = __require("services.meta")
local tree = __require("collectors.tree")
local parts = __require("collectors.parts")
local scripts = __require("collectors.scripts")
local attrs = __require("collectors.attrs")
local assets = __require("collectors.assets")
local players = __require("collectors.players")
local lighting = __require("collectors.lighting")
local remotes = __require("collectors.remotes")
local spy = __require("spy.remote_spy")
local probe = __require("spy.probe")
local writer = __require("export.writer")
local report = __require("export.report")
local capture = __require("capture.session")
local menu = __require("ui.menu")

M.version = config.version

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for key, entry in pairs(value) do
        out[key] = copy(entry)
    end
    return out
end

local function merge(dst, src)
    if type(src) ~= "table" then
        return dst
    end
    for key, value in pairs(src) do
        if type(value) == "table" and type(dst[key]) == "table" then
            merge(dst[key], value)
        elseif value ~= nil then
            dst[key] = value
        end
    end
    return dst
end

local function makeConfig(userConfig)
    local cfg = copy(config.defaults)
    merge(cfg, userConfig)
    cfg.version = config.version
    cfg.schema = config.schema
    return cfg
end

function M.run(userConfig)
    local started = os.clock()
    local cfg = makeConfig(userConfig)
    log.setLevel(cfg.verbose and 2 or 1)

    if cfg.menu ~= false then
        local okOpen, opened, menuErr = pcall(menu.open, cfg)
        if okOpen and opened then
            print("[server-dumb] menu ready | start capture, climb, then stop & save")
            return { menu = true, version = M.version, config = cfg }
        end
        log.warn("menu unavailable: " .. tostring(menuErr or opened) .. " | running full dump")
    end

    local ctx = {
        meta = {},
        nodes = {},
        tree = nil,
        parts = {},
        scripts = {},
        attrs = {},
        assets = {},
        players = {},
        lighting = {},
        remotes = {},
        probes = nil,
        counts = {},
        truncated = {},
        errors = {},
        executor = {
            name = env.executorName,
            version = env.executorVersion,
        },
        capabilities = env.capabilityList(),
        started_at = util.isoNow(),
    }

    local function stage(stageName, fn)
        local ok, err = pcall(fn)
        if not ok then
            ctx.errors[#ctx.errors + 1] = {
                stage = stageName,
                error = tostring(err),
            }
            log.error(stageName .. ": " .. tostring(err))
        end
    end

    log.info("start " .. config.name .. " v" .. config.version .. " | " .. tostring(env.executorName))

    stage("meta", function()
        ctx.meta = metaModule.collect()
    end)

    local passes = cfg.stream_passes
    if type(passes) ~= "number" then
        local streaming = false
        pcall(function()
            streaming = workspace.StreamingEnabled == true
        end)
        passes = streaming and 2 or 1
    end

    stage("tree", function()
        local best = nil
        local merged = {}
        local seen = {}
        for pass = 1, passes do
            local result = tree.scan(game, cfg)
            if not best or result.counts.instances > best.counts.instances then
                best = result
            end
            for i = 1, #result.nodes do
                local inst = result.nodes[i]
                if not seen[inst] then
                    seen[inst] = true
                    merged[#merged + 1] = inst
                end
            end
            if pass < passes then
                sched.wait(0.5)
            end
        end
        ctx.tree = best
        ctx.nodes = merged
        ctx.counts.instances = #merged
        ctx.truncated.instances = best and best.counts.truncated or false
    end)
    ctx.counts.instances = ctx.counts.instances or #ctx.nodes

    stage("parts", function()
        local list, truncated = parts.collect(ctx.nodes, cfg)
        ctx.parts = list
        ctx.truncated.parts = truncated
    end)

    stage("scripts", function()
        local list, truncated = scripts.collect(ctx.nodes, cfg)
        ctx.scripts = list
        ctx.truncated.scripts = truncated
    end)

    stage("attrs", function()
        local list, truncated = attrs.collect(ctx.nodes, cfg)
        ctx.attrs = list
        ctx.truncated.attrs = truncated
    end)

    stage("assets", function()
        local list, truncated = assets.collect(ctx.nodes, cfg)
        ctx.assets = list
        ctx.truncated.assets = truncated
    end)

    stage("players", function()
        ctx.players = players.collect()
    end)

    stage("lighting", function()
        ctx.lighting = lighting.collect()
    end)

    stage("remotes", function()
        local list, truncated = remotes.collect(ctx.nodes)
        ctx.remotes = list
        ctx.truncated.remotes = truncated
    end)

    ctx.counts.parts = #ctx.parts
    ctx.counts.scripts = #ctx.scripts
    ctx.counts.attrs = #ctx.attrs
    ctx.counts.assets = #ctx.assets
    ctx.counts.players = #ctx.players
    ctx.counts.remotes = #ctx.remotes

    local paths = nil
    stage("writer", function()
        paths = writer.prepare(cfg)
    end)
    if not paths then
        paths = {
            base = cfg.base,
            root = cfg.base .. "/" .. tostring(game.PlaceId) .. "/" .. util.stampNow(),
            scripts = "",
            spy = "",
        }
    end
    ctx.paths = paths

    local function export(name, fn)
        stage("export:" .. name, fn)
    end

    if cfg.collect.tree and ctx.tree then
        export("tree", function()
            writer.writeText(paths.root .. "/tree.txt", table.concat(ctx.tree.lines, "\n"))
        end)
    end
    if cfg.collect.parts then
        export("parts", function()
            writer.writeJson(paths.root .. "/parts.json", ctx.parts)
        end)
    end
    if cfg.collect.scripts then
        export("scripts", function()
            writer.writeScripts(ctx.scripts, paths)
        end)
    end
    if cfg.collect.attrs then
        export("attrs", function()
            writer.writeJson(paths.root .. "/attrs.json", ctx.attrs)
        end)
    end
    if cfg.collect.assets then
        export("assets", function()
            writer.writeJson(paths.root .. "/assets.json", ctx.assets)
        end)
    end
    if cfg.collect.players then
        export("players", function()
            writer.writeJson(paths.root .. "/players.json", ctx.players)
        end)
    end
    if cfg.collect.lighting then
        export("lighting", function()
            writer.writeJson(paths.root .. "/lighting.json", ctx.lighting)
        end)
    end
    if cfg.collect.remotes then
        export("remotes", function()
            writer.writeJson(paths.root .. "/remotes.json", ctx.remotes)
        end)
    end
    export("meta", function()
        writer.writeJson(paths.root .. "/meta.json", ctx.meta, true)
    end)

    if cfg.probe then
        stage("probe", function()
            ctx.probes = probe.run(cfg)
            writer.writeJson(paths.root .. "/probes.json", ctx.probes)
        end)
    end

    if cfg.spy then
        stage("spy", function()
            local okSpy, errSpy = spy.start(paths.spy .. "/remotes.jsonl")
            if not okSpy then
                error(tostring(errSpy))
            end
        end)
        if cfg.spy_seconds and cfg.spy_seconds > 0 then
            sched.spawn(function()
                sched.wait(cfg.spy_seconds)
                spy.stop()
                log.info("spy auto-stopped after " .. tostring(cfg.spy_seconds) .. "s")
            end)
        end
    end

    if cfg.plugin_url and type(cfg.plugin_url) == "string" then
        stage("plugin", function()
            local body = env.httpGet(cfg.plugin_url)
            if not body then
                error("plugin fetch failed")
            end
            local chunk, loadErr = loadstring(body)
            if not chunk then
                error("plugin load failed: " .. tostring(loadErr))
            end
            local okLoad, factory = pcall(chunk)
            if not okLoad or type(factory) ~= "function" then
                error("plugin did not return a function")
            end
            local okRun, extra = pcall(factory, ctx, cfg)
            if not okRun then
                error("plugin failed: " .. tostring(extra))
            end
            if extra ~= nil then
                writer.writeJson(paths.root .. "/plugin_output.json", extra)
            end
        end)
    end

    ctx.counts.parts = #ctx.parts
    ctx.counts.scripts = #ctx.scripts
    ctx.counts.attrs = #ctx.attrs
    ctx.counts.assets = #ctx.assets
    ctx.counts.players = #ctx.players
    ctx.counts.remotes = #ctx.remotes
    ctx.counts.instances = ctx.counts.instances or #ctx.nodes
    ctx.counts.errors = #ctx.errors

    stage("manifest", function()
        writer.writeJson(paths.root .. "/manifest.json", report.manifest(ctx, cfg, paths), true)
        writer.writeText(paths.root .. "/summary.md", report.summary(ctx, cfg, paths))
    end)

    local elapsed = os.clock() - started
    print(string.format(
        "[server-dumb] done in %.2fs | nodes %d | parts %d | scripts %d | remotes %d",
        elapsed, ctx.counts.instances, ctx.counts.parts, ctx.counts.scripts, ctx.counts.remotes
    ))
    print("[server-dumb] output: " .. tostring(paths.root))
    if not fs.writeSupport then
        print("[server-dumb] writefile unavailable: files were not written; read console warnings")
    end

    return ctx
end

function M.stopSpy()
    return spy.stop()
end

function M.flushSpy()
    return spy.flushNow()
end

function M.openMenu(cfg)
    return menu.open(makeConfig(cfg))
end

function M.startCapture(cfg)
    return capture.start(makeConfig(cfg))
end

function M.stopCapture(cfg)
    return capture.stop(makeConfig(cfg))
end

function M.exportCapture(cfg)
    return capture.export(makeConfig(cfg))
end

function M.captureStats()
    return capture.stats()
end

M.defaultConfig = config.defaults

return M
end)

-- ============================================================
-- bootstrap
-- ============================================================
local __api = __require("init")
local __genv = _G
do
    local ok, value = pcall(function()
        if type(getgenv) == "function" then
            return getgenv()
        end
        return _G
    end)
    if ok and type(value) == "table" then
        __genv = value
    end
end
__genv.SERVER_DUMB = __api
if not __genv.SERVER_DUMB_MANUAL then
    local ok, err = pcall(__api.run, __genv.SERVER_DUMB_CONFIG)
    if not ok then
        warn("[server-dumb] " .. tostring(err))
    end
end
return __api

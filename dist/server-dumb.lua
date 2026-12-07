-- server-dumb build
-- generated: 2026-12-07T19:55:48Z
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

-- ------------------------------------------------------------------ decode
-- Small recursive-descent decoder for the JSON written by this tool. It
-- returns value on success and value, error on failure. Null is decoded as
-- nil, which is fine for reading checkpoints and remote arguments.

local ESCAPES = {
    ['"'] = '"',
    ["\\"] = "\\",
    ["/"] = "/",
    ["b"] = "\b",
    ["f"] = "\f",
    ["n"] = "\n",
    ["r"] = "\r",
    ["t"] = "\t",
}

local function decodeError(message, position)
    error(message .. " at " .. tostring(position), 0)
end

local function skipSpace(text, position)
    while true do
        local ch = text:sub(position, position)
        if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
            position = position + 1
        else
            return position
        end
    end
end

local function utf8Char(code)
    if code < 128 then
        return string.char(code)
    end
    if code < 2048 then
        return string.char(
            192 + math.floor(code / 64),
            128 + (code % 64)
        )
    end
    if code < 65536 then
        return string.char(
            224 + math.floor(code / 4096),
            128 + (math.floor(code / 64) % 64),
            128 + (code % 64)
        )
    end
    return "?"
end

local function parseString(text, position)
    local out = {}
    position = position + 1
    while true do
        local ch = text:sub(position, position)
        if ch == "" then
            decodeError("unterminated string", position)
        end
        if ch == '"' then
            return table.concat(out), position + 1
        end
        if ch == "\\" then
            local esc = text:sub(position + 1, position + 1)
            if esc == "u" then
                local code = tonumber(text:sub(position + 2, position + 5), 16)
                if not code then
                    decodeError("bad unicode escape", position)
                end
                out[#out + 1] = utf8Char(code)
                position = position + 6
            else
                local mapped = ESCAPES[esc]
                if not mapped then
                    decodeError("bad escape", position)
                end
                out[#out + 1] = mapped
                position = position + 2
            end
        else
            out[#out + 1] = ch
            position = position + 1
        end
    end
end

local function parseNumber(text, position)
    local start = position
    while true do
        local ch = text:sub(position, position)
        if ch == "" or not ch:match("[%d%+%-%.eE]") then
            break
        end
        position = position + 1
    end
    local numberValue = tonumber(text:sub(start, position - 1))
    if not numberValue then
        decodeError("bad number", start)
    end
    return numberValue, position
end

local parseValue

local function parseArray(text, position)
    local out = {}
    position = skipSpace(text, position)
    if text:sub(position, position) == "]" then
        return out, position + 1
    end
    while true do
        local item, nextPosition = parseValue(text, position)
        out[#out + 1] = item
        position = skipSpace(text, nextPosition)
        local ch = text:sub(position, position)
        if ch == "]" then
            return out, position + 1
        end
        if ch ~= "," then
            decodeError("expected , or ]", position)
        end
        position = position + 1
    end
end

local function parseObject(text, position)
    local out = {}
    position = skipSpace(text, position)
    if text:sub(position, position) == "}" then
        return out, position + 1
    end
    while true do
        position = skipSpace(text, position)
        if text:sub(position, position) ~= '"' then
            decodeError("expected key", position)
        end
        local key
        key, position = parseString(text, position)
        position = skipSpace(text, position)
        if text:sub(position, position) ~= ":" then
            decodeError("expected :", position)
        end
        local item, nextPosition = parseValue(text, position + 1)
        if item ~= nil then
            out[key] = item
        end
        position = skipSpace(text, nextPosition)
        local ch = text:sub(position, position)
        if ch == "}" then
            return out, position + 1
        end
        if ch ~= "," then
            decodeError("expected , or }", position)
        end
        position = position + 1
    end
end

parseValue = function(text, position)
    position = skipSpace(text, position)
    local ch = text:sub(position, position)
    if ch == "{" then
        return parseObject(text, position + 1)
    end
    if ch == "[" then
        return parseArray(text, position + 1)
    end
    if ch == '"' then
        return parseString(text, position)
    end
    if ch == "t" then
        if text:sub(position, position + 3) ~= "true" then
            decodeError("bad literal", position)
        end
        return true, position + 4
    end
    if ch == "f" then
        if text:sub(position, position + 4) ~= "false" then
            decodeError("bad literal", position)
        end
        return false, position + 5
    end
    if ch == "n" then
        if text:sub(position, position + 3) ~= "null" then
            decodeError("bad literal", position)
        end
        return nil, position + 4
    end
    if ch == "-" or ch:match("%d") then
        return parseNumber(text, position)
    end
    decodeError("unexpected character", position)
end

function M.decode(text)
    if type(text) ~= "string" then
        return nil, "expected a string"
    end
    local ok, result = pcall(function()
        local decoded, position = parseValue(text, 1)
        position = skipSpace(text, position)
        if position <= #text then
            decodeError("trailing characters", position)
        end
        return decoded
    end)
    if ok then
        return result
    end
    return nil, tostring(result)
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
M.UserInputService = service("UserInputService")
M.TweenService = service("TweenService")
M.TeleportService = service("TeleportService")
M.VirtualUser = service("VirtualUser")
M.GuiService = service("GuiService")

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
M.version = "1.2.0"
M.schema = 1

M.defaults = {
    base = "server-dumb",
    menu = true,
    menu_key = "RightShift",
    capture_interval = 1,
    capture_rescan = 20,
    capture_autosave = 30,
    capture_max_parts = 120000,
    capture_spy = true,
    capture_landmark_roots = { "SummitKitSistem" },
    capture_teleport_height = 3.5,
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

    local Workspace = refs.Workspace
    if Workspace then
        local okConn, conn = pcall(function()
            return Workspace.DescendantAdded:Connect(onDescendantAdded)
        end)
        if okConn then
            state.conn = conn
        end
    end

    refreshPlayers()
    scanWorkspace()
    collectRemotes()
    scanPlayers()

    pcall(writeLive)
    state.lastAutosave = now()
    state.lastPlayers = now()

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

    -- Pointer to the newest export, used by the teleport tab to recover
    -- checkpoints from earlier sessions without walking the disk.
    local base = tostring((state.cfg and state.cfg.base) or activeCfg.base or "server-dumb")
    local placeRoot = base .. "/" .. tostring(game.PlaceId)
    fs.mkdir(placeRoot)
    writer.writeText(placeRoot .. "/latest.txt", root)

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

-- Live checkpoint records, newest capture data. Returns a new array so menu
-- code can sort or annotate without touching the session table.
function M.checkpoints()
    return sortedCheckpoints()
end

-- Static remote registry collected when capture started.
function M.remotes()
    return state.remoteList
end

return M
end)

-- ============================================================
-- module: features.teleport
-- ============================================================
__define("features.teleport", function()
-- Checkpoint discovery and teleporting.
-- Live data comes from the capture session when it is running, otherwise from
-- a workspace scan. The newest saved capture is merged in so checkpoints from
-- earlier sessions stay available after a rejoin or respawn.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local fs = __require("core.fs")
local json = __require("core.json")
local log = __require("core.log")
local sched = __require("core.sched")
local util = __require("core.util")
local capture = __require("capture.session")

local state = {
    cfg = nil,
    cache = {},
    live = {},
    saved = {},
    savedRoot = nil,
    lastSaved = 0,
    lastScan = 0,
    scanning = false,
}

local LIVE_TTL = 15
local SAVED_TTL = 30

local function cfg()
    return state.cfg or {}
end

local function now()
    local ok, value = pcall(env.tick)
    if ok and type(value) == "number" then
        return value
    end
    return os.time()
end

function M.setConfig(config)
    state.cfg = config or {}
end

local function localPlayer()
    local Players = refs.Players
    return Players and Players.LocalPlayer or nil
end

local function characterRoot()
    local player = localPlayer()
    local character = player and player.Character
    if not character then
        return nil, nil
    end
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root then
        root = character.PrimaryPart
    end
    return character, root
end

local function distanceTo(position)
    local _, root = characterRoot()
    if not root or type(position) ~= "Vector3" then
        return nil
    end
    return math.floor((root.Position - position).Magnitude + 0.5)
end

local function orderFor(name)
    local text = tostring(name)
    local number = text:match("^CP%s*0*(%d+)$")
    if number then
        return tonumber(number), "CP" .. tostring(tonumber(number))
    end
    number = text:match("^Checkpoint%s*0*(%d+)$")
    if number then
        return tonumber(number), "Checkpoint " .. tostring(tonumber(number))
    end
    local lower = text:lower()
    if lower == "basecamp" then
        return 0, "Basecamp"
    end
    if lower == "spawnlocation" then
        return -1, "Spawn"
    end
    if lower == "peak" or lower == "summit" or lower == "puncak" then
        return 10000, text
    end
    return nil, nil
end

local function normalize(record, source)
    local name = tostring(record.name or "?")
    local order = orderFor(name) or 9000
    return {
        name = name,
        raw_name = name,
        path = record.path,
        order = order,
        pos = record.pos,
        size = record.size,
        tp = record.tp,
        source = source,
    }
end

local function targetOf(record)
    local height = tonumber(cfg().capture_teleport_height) or 3.5
    local tp = record.tp
    if type(tp) == "table" then
        local x, y, z = tp[1] or 0, tp[2] or 0, tp[3] or 0
        if x ~= 0 or y ~= 0 or z ~= 0 then
            return Vector3.new(x, y + height, z), "tp"
        end
    end
    local pos = type(record.pos) == "table" and record.pos or { 0, 0, 0 }
    local size = type(record.size) == "table" and record.size or { 0, 0, 0 }
    local y = (pos[2] or 0) + math.abs(size[2] or 0) / 2 + height
    return Vector3.new(pos[1] or 0, y, pos[3] or 0), "top"
end

local function playerNames()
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
    return set
end

local function scanWorkspace()
    state.scanning = true
    local found = {}
    local names = playerNames()

    local ok = pcall(function()
        local Workspace = refs.Workspace
        if not Workspace then
            return
        end
        local list = Workspace:GetDescendants()
        for i = 1, #list do
            local inst = list[i]
            local order = orderFor(inst.Name)
            if order then
                local isPart = false
                pcall(function()
                    isPart = inst:IsA("BasePart")
                end)
                if isPart then
                    local path = inst:GetFullName()
                    local top = path:match("^Workspace%.([^%.]+)%.")
                    if not top or not names[top] then
                        local pos = util.vectorToTable(inst.Position)
                        local size = util.vectorToTable(inst.Size)
                        local tp = nil
                        local child = inst:FindFirstChild("TP")
                        if child and child:IsA("BasePart") then
                            tp = util.vectorToTable(child.Position)
                        end
                        found[#found + 1] = normalize({
                            name = inst.Name,
                            path = path,
                            pos = pos,
                            size = size,
                            tp = tp,
                        }, "live")
                    end
                end
            end
            sched.maybeYield(2000)
        end
    end)

    state.scanning = false
    state.lastScan = now()
    if ok then
        state.live = found
    end
    return found
end

local function loadSaved()
    local exported = capture.stats().exported
    if exported and exported ~= state.savedRoot then
        state.lastSaved = 0
    end
    if now() - state.lastSaved < SAVED_TTL then
        return state.saved
    end
    state.lastSaved = now()

    local base = tostring(cfg().base or "server-dumb")
    local place = tostring(game.PlaceId)
    local root = fs.read(base .. "/" .. place .. "/latest.txt")
    if type(root) ~= "string" then
        state.saved = {}
        state.savedRoot = nil
        return state.saved
    end
    root = root:gsub("%s+$", "")
    if root == "" then
        state.saved = {}
        state.savedRoot = nil
        return state.saved
    end

    local text = fs.read(root .. "/checkpoints.json")
    local decoded = text and json.decode(text) or nil
    local out = {}
    if type(decoded) == "table" then
        for i = 1, #decoded do
            local record = decoded[i]
            if type(record) == "table" and record.name then
                out[#out + 1] = normalize(record, "saved")
            end
        end
    end
    state.saved = out
    state.savedRoot = exported or root
    return out
end

local function merge(live, saved)
    local byName = {}
    for i = 1, #saved do
        local record = saved[i]
        byName[string.lower(record.name)] = record
    end
    for i = 1, #live do
        local record = live[i]
        byName[string.lower(record.name)] = record
    end

    local list = {}
    for _, record in pairs(byName) do
        record.target, record.target_mode = targetOf(record)
        record.distance = distanceTo(record.target)
        list[#list + 1] = record
    end
    table.sort(list, function(a, b)
        if a.order == b.order then
            return a.name < b.name
        end
        return a.order < b.order
    end)
    return list
end

local function liveRecords(force)
    if capture.isActive() then
        local list = capture.checkpoints()
        if type(list) == "table" and #list > 0 then
            local out = {}
            for i = 1, #list do
                out[i] = normalize(list[i], "live")
            end
            return out
        end
    end
    if force or now() - state.lastScan >= LIVE_TTL then
        return scanWorkspace()
    end
    return state.live
end

function M.list(force)
    if state.scanning and not force then
        return state.cache
    end
    if force then
        state.lastSaved = 0
        state.lastScan = 0
    end
    state.cache = merge(liveRecords(force), loadSaved())
    return state.cache
end

function M.refresh()
    return M.list(true)
end

function M.target(record)
    if not record then
        return nil
    end
    local target = record.target
    if not target then
        target = targetOf(record)
    end
    return target
end

function M.teleportTo(record)
    if type(record) ~= "table" then
        return false, "no record"
    end
    local target = M.target(record)
    if not target then
        return false, "no target"
    end
    local character, root = characterRoot()
    if not character or not root then
        return false, "character not loaded"
    end

    local goal = CFrame.new(target)
    local ok = pcall(function()
        character:PivotTo(goal)
    end)
    if not ok then
        local okRoot = pcall(function()
            root.CFrame = goal
        end)
        if not okRoot then
            return false, "teleport rejected"
        end
    end
    pcall(function()
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    log.info("teleport: " .. tostring(record.name) .. " | " .. tostring(record.target_mode or "top"))
    return true
end

function M.teleportToName(name)
    local wanted = string.lower(tostring(name))
    local list = M.list()
    for i = 1, #list do
        local record = list[i]
        if string.lower(record.name) == wanted or string.lower(record.raw_name or "") == wanted then
            return M.teleportTo(record)
        end
    end
    return false, "not found: " .. tostring(name)
end

function M.teleportToPosition(position)
    if type(position) ~= "Vector3" then
        return false, "bad position"
    end
    local character, root = characterRoot()
    if not character or not root then
        return false, "character not loaded"
    end
    local goal = CFrame.new(position + Vector3.new(0, 3.5, 0))
    local ok = pcall(function()
        character:PivotTo(goal)
    end)
    if not ok then
        local okRoot = pcall(function()
            root.CFrame = goal
        end)
        if not okRoot then
            return false, "teleport rejected"
        end
    end
    pcall(function()
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    return true
end

function M.teleportToAim(distance)
    local Workspace = refs.Workspace
    local camera = Workspace and Workspace.CurrentCamera
    if not camera then
        return false, "no camera"
    end
    local origin = camera.CFrame.Position
    local direction = camera.CFrame.LookVector * (tonumber(distance) or 500)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local character = characterRoot()
    params.FilterDescendantsInstances = character and { character } or {}
    local result = Workspace:Raycast(origin, direction, params)
    if result then
        return M.teleportToPosition(result.Position)
    end
    return M.teleportToPosition(origin + direction)
end

function M.highest()
    local list = M.list()
    local best = nil
    for i = 1, #list do
        local record = list[i]
        if record.target then
            if not best or record.target.Y > best.target.Y then
                best = record
            end
        end
    end
    return best
end

function M.find(name)
    local wanted = string.lower(tostring(name))
    local list = M.list()
    for i = 1, #list do
        if string.lower(list[i].name) == wanted then
            return list[i]
        end
    end
    return nil
end

function M.localPosition()
    local _, root = characterRoot()
    return root and root.Position or nil
end

function M.asText(list)
    local records = list or M.list()
    local lines = {}
    for i = 1, #records do
        local record = records[i]
        local target = record.target
        lines[#lines + 1] = string.format(
            "%s | %s | %.1f, %.1f, %.1f",
            tostring(record.name),
            tostring(record.path),
            target and target.X or 0,
            target and target.Y or 0,
            target and target.Z or 0
        )
    end
    return table.concat(lines, "\n")
end

return M
end)

-- ============================================================
-- module: features.movement
-- ============================================================
__define("features.movement", function()
-- Movement helpers used by the menu: speed, jump, fly, noclip, fullbright.
-- Every hook is lazy: nothing is connected until a feature is enabled.
local M = {}

local refs = __require("services.refs")
local log = __require("core.log")
local sched = __require("core.sched")

local state = {
    walkSpeed = 16,
    jumpPower = 50,
    flySpeed = 60,
    infiniteJump = false,
    fly = false,
    noclip = false,
    fullbright = false,
    antiAfk = false,
    touchedWalk = false,
    touchedJump = false,
    charConn = nil,
    inputConn = nil,
    stepConn = nil,
    flyConn = nil,
    flyBody = nil,
    flyHum = nil,
    antiAfkRunning = false,
    noclipSaved = {},
    lightingSaved = nil,
}

local function localPlayer()
    local Players = refs.Players
    return Players and Players.LocalPlayer or nil
end

local function character()
    local player = localPlayer()
    return player and player.Character or nil
end

local function characterParts()
    local char = character()
    if not char then
        return nil, nil, nil
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
    return char, root, hum
end

local function applyWalk()
    local _, _, hum = characterParts()
    if hum then
        pcall(function()
            hum.WalkSpeed = state.walkSpeed
        end)
    end
end

local function applyJump()
    local _, _, hum = characterParts()
    if hum then
        pcall(function()
            hum.UseJumpPower = true
            hum.JumpPower = state.jumpPower
        end)
    end
end

local function bindCharacter()
    local player = localPlayer()
    if not player or state.charConn then
        return
    end
    state.charConn = player.CharacterAdded:Connect(function()
        sched.spawn(function()
            sched.wait(0.6)
            if state.touchedWalk then
                applyWalk()
            end
            if state.touchedJump then
                applyJump()
            end
            if state.fly then
                M.setFly(true)
            end
        end)
    end)
end

local function ensureInput()
    local UIS = refs.UserInputService
    if not UIS or state.inputConn then
        return
    end
    state.inputConn = UIS.JumpRequest:Connect(function()
        if not state.infiniteJump then
            return
        end
        local _, _, hum = characterParts()
        if hum then
            pcall(function()
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end)
        end
    end)
end

local function ensureStep()
    local RunService = refs.RunService
    if not RunService or state.stepConn then
        return
    end
    state.stepConn = RunService.Stepped:Connect(function()
        if not state.noclip then
            return
        end
        local char = character()
        if not char then
            return
        end
        local list = char:GetDescendants()
        for i = 1, #list do
            local part = list[i]
            local isPart = false
            pcall(function()
                isPart = part:IsA("BasePart") and part.Name ~= "HumanoidRootPart"
            end)
            if isPart then
                if state.noclipSaved[part] == nil then
                    state.noclipSaved[part] = part.CanCollide
                end
                pcall(function()
                    part.CanCollide = false
                end)
            end
        end
    end)
end

local function detachFly()
    if state.flyConn then
        pcall(function()
            state.flyConn:Disconnect()
        end)
        state.flyConn = nil
    end
    if state.flyBody then
        pcall(function()
            state.flyBody:Destroy()
        end)
        state.flyBody = nil
    end
    if state.flyHum then
        pcall(function()
            state.flyHum.PlatformStand = false
        end)
        state.flyHum = nil
    end
end

local function updateFly()
    local body = state.flyBody
    if not body or not body.Parent then
        detachFly()
        return
    end
    local UIS = refs.UserInputService
    local camera = refs.Workspace and refs.Workspace.CurrentCamera
    local move = Vector3.new(0, 0, 0)
    if UIS and camera then
        local look = camera.CFrame.LookVector
        local right = camera.CFrame.RightVector
        if UIS:IsKeyDown(Enum.KeyCode.W) then
            move = move + look
        end
        if UIS:IsKeyDown(Enum.KeyCode.S) then
            move = move - look
        end
        if UIS:IsKeyDown(Enum.KeyCode.D) then
            move = move + right
        end
        if UIS:IsKeyDown(Enum.KeyCode.A) then
            move = move - right
        end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then
            move = move + Vector3.new(0, 1, 0)
        end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.LeftShift) then
            move = move - Vector3.new(0, 1, 0)
        end
    end
    if move.Magnitude > 0 then
        move = move.Unit
    end
    body.Velocity = move * state.flySpeed
end

local function attachFly()
    detachFly()
    local _, root, hum = characterParts()
    if not root then
        return false, "character not loaded"
    end
    local RunService = refs.RunService
    local body = Instance.new("BodyVelocity")
    body.Name = "server-dumb-fly"
    body.MaxForce = Vector3.new(100000, 100000, 100000)
    body.Velocity = Vector3.new(0, 0, 0)
    body.Parent = root
    state.flyBody = body
    state.flyHum = hum
    if hum then
        pcall(function()
            hum.PlatformStand = true
        end)
    end
    if RunService then
        state.flyConn = RunService.RenderStepped:Connect(updateFly)
    end
    return true
end

function M.setup()
    bindCharacter()
    ensureInput()
    ensureStep()
    return true
end

function M.setWalkSpeed(value)
    value = math.max(1, math.min(500, tonumber(value) or 16))
    state.walkSpeed = value
    state.touchedWalk = true
    M.setup()
    applyWalk()
    return value
end

function M.setJumpPower(value)
    value = math.max(1, math.min(1000, tonumber(value) or 50))
    state.jumpPower = value
    state.touchedJump = true
    M.setup()
    applyJump()
    return value
end

function M.setFlySpeed(value)
    state.flySpeed = math.max(5, math.min(500, tonumber(value) or 60))
    return state.flySpeed
end

function M.setInfiniteJump(on)
    state.infiniteJump = on == true
    M.setup()
    return state.infiniteJump
end

function M.setFly(on)
    if on then
        M.setup()
        local ok, err = attachFly()
        state.fly = ok == true
        if not ok then
            log.warn("fly: " .. tostring(err))
        end
        return state.fly, err
    end
    state.fly = false
    detachFly()
    return true
end

function M.setNoclip(on)
    if not on then
        for part, value in pairs(state.noclipSaved) do
            pcall(function()
                if part.Parent then
                    part.CanCollide = value
                end
            end)
        end
        state.noclipSaved = {}
    end
    state.noclip = on == true
    M.setup()
    return state.noclip
end

function M.setFullbright(on)
    local Lighting = refs.Lighting
    if not Lighting then
        return false, "no Lighting"
    end
    if on then
        if not state.lightingSaved then
            state.lightingSaved = {
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                FogEnd = Lighting.FogEnd,
                GlobalShadows = Lighting.GlobalShadows,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
            }
        end
        pcall(function()
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.FogEnd = 1000000
            Lighting.GlobalShadows = false
            Lighting.Ambient = Color3.fromRGB(190, 190, 190)
            Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190)
        end)
        state.fullbright = true
    else
        local saved = state.lightingSaved
        if saved then
            pcall(function()
                Lighting.Brightness = saved.Brightness
                Lighting.ClockTime = saved.ClockTime
                Lighting.FogEnd = saved.FogEnd
                Lighting.GlobalShadows = saved.GlobalShadows
                Lighting.Ambient = saved.Ambient
                Lighting.OutdoorAmbient = saved.OutdoorAmbient
            end)
            state.lightingSaved = nil
        end
        state.fullbright = false
    end
    return state.fullbright
end

function M.setAntiAfk(on)
    state.antiAfk = on == true
    if state.antiAfk and not state.antiAfkRunning then
        state.antiAfkRunning = true
        sched.spawn(function()
            while state.antiAfk do
                local VirtualUser = refs.VirtualUser
                if VirtualUser then
                    pcall(function()
                        VirtualUser:CaptureController()
                        VirtualUser:ClickButton1(Vector2.new(0, 0))
                    end)
                end
                sched.wait(60)
            end
            state.antiAfkRunning = false
        end)
    end
    return state.antiAfk
end

function M.resetCharacter()
    local char = character()
    if not char then
        return false, "character not loaded"
    end
    local ok = pcall(function()
        char:BreakJoints()
    end)
    if not ok then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            pcall(function()
                hum.Health = 0
            end)
        end
    end
    return true
end

function M.snapshot()
    local _, root, hum = characterParts()
    return {
        walkSpeed = state.walkSpeed,
        jumpPower = state.jumpPower,
        flySpeed = state.flySpeed,
        infiniteJump = state.infiniteJump,
        fly = state.fly,
        noclip = state.noclip,
        fullbright = state.fullbright,
        antiAfk = state.antiAfk,
        currentWalkSpeed = hum and hum.WalkSpeed or state.walkSpeed,
        currentJumpPower = hum and hum.JumpPower or state.jumpPower,
        position = root and root.Position or nil,
    }
end

return M
end)

-- ============================================================
-- module: features.player_tools
-- ============================================================
__define("features.player_tools", function()
-- Player list helpers for the menu: distance, teleport, spectate.
local M = {}

local refs = __require("services.refs")
local capture = __require("capture.session")

local state = {
    spectating = nil,
}

local function localPlayer()
    local Players = refs.Players
    return Players and Players.LocalPlayer or nil
end

local function rootOf(player)
    local character = player and player.Character
    if not character then
        return nil
    end
    return character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
end

local function localRoot()
    return rootOf(localPlayer())
end

function M.list()
    local Players = refs.Players
    if not Players then
        return {}
    end
    local ok, list = pcall(function()
        return Players:GetPlayers()
    end)
    if not ok or type(list) ~= "table" then
        return {}
    end

    local me = localPlayer()
    local myRoot = localRoot()
    local out = {}
    for i = 1, #list do
        local player = list[i]
        local character = player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid") or nil
        local root = rootOf(player)
        local record = {
            name = player.Name,
            display_name = player.DisplayName,
            user_id = player.UserId,
            is_local = player == me,
            health = hum and math.floor(hum.Health + 0.5) or nil,
            max_health = hum and math.floor(hum.MaxHealth + 0.5) or nil,
        }
        if root and myRoot then
            record.distance = math.floor((root.Position - myRoot.Position).Magnitude + 0.5)
        end
        if root then
            record.position = root.Position
        end
        out[#out + 1] = record
    end
    table.sort(out, function(a, b)
        if a.is_local ~= b.is_local then
            return a.is_local
        end
        return string.lower(a.name) < string.lower(b.name)
    end)
    return out
end

function M.find(name)
    local wanted = string.lower(tostring(name))
    local list = M.list()
    for i = 1, #list do
        local record = list[i]
        if string.lower(record.name) == wanted or string.lower(record.display_name) == wanted then
            return record
        end
    end
    return nil
end

function M.teleportTo(name)
    local Players = refs.Players
    local record = M.find(name)
    if not Players or not record then
        return false, "player not found"
    end
    local player = Players:FindFirstChild(record.name)
    local targetRoot = rootOf(player)
    if not targetRoot then
        return false, "target has no character"
    end
    local me = localPlayer()
    local character = me and me.Character
    local root = localRoot()
    if not character or not root then
        return false, "character not loaded"
    end
    local goal = CFrame.new(targetRoot.Position + Vector3.new(0, 2, 0))
    local ok = pcall(function()
        character:PivotTo(goal)
    end)
    if not ok then
        local okRoot = pcall(function()
            root.CFrame = goal
        end)
        if not okRoot then
            return false, "teleport rejected"
        end
    end
    pcall(function()
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    return true
end

function M.spectate(name)
    local Players = refs.Players
    local Workspace = refs.Workspace
    if not Players or not Workspace then
        return false, "services missing"
    end
    local player = Players:FindFirstChild(tostring(name))
    local character = player and player.Character
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    local camera = Workspace.CurrentCamera
    if not hum or not camera then
        return false, "target has no humanoid"
    end
    camera.CameraSubject = hum
    state.spectating = player.Name
    return true
end

function M.unspectate()
    local Workspace = refs.Workspace
    local camera = Workspace and Workspace.CurrentCamera
    local character = localPlayer() and localPlayer().Character
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if camera and hum then
        camera.CameraSubject = hum
    end
    state.spectating = nil
    return true
end

function M.spectating()
    return state.spectating
end

function M.names()
    local list = M.list()
    local out = {}
    for i = 1, #list do
        out[#out + 1] = list[i].name
    end
    return out
end

-- Kept for parity with the capture tab, which wants a quick count without
-- rebuilding the whole list.
function M.count()
    local stats = capture.stats()
    return stats.players
end

return M
end)

-- ============================================================
-- module: features.remote_tools
-- ============================================================
__define("features.remote_tools", function()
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
end)

-- ============================================================
-- module: ui.theme
-- ============================================================
__define("ui.theme", function()
-- Shared palette for every menu panel.
local M = {}

M.colors = {
    bg = Color3.fromRGB(17, 17, 21),
    panel = Color3.fromRGB(26, 26, 32),
    panel2 = Color3.fromRGB(35, 35, 43),
    text = Color3.fromRGB(238, 238, 243),
    muted = Color3.fromRGB(150, 150, 162),
    accent = Color3.fromRGB(62, 190, 132),
    accent2 = Color3.fromRGB(88, 152, 236),
    danger = Color3.fromRGB(214, 86, 86),
    warning = Color3.fromRGB(226, 178, 84),
    button = Color3.fromRGB(45, 45, 55),
    line = Color3.fromRGB(58, 58, 70),
    shadow = Color3.fromRGB(8, 8, 10),
}

M.fonts = {
    body = Enum.Font.Gotham,
    medium = Enum.Font.GothamMedium,
    bold = Enum.Font.GothamBold,
    code = Enum.Font.Code,
}

M.pad = 8
M.gap = 6

return M
end)

-- ============================================================
-- module: ui.widgets
-- ============================================================
__define("ui.widgets", function()
-- Small widget kit for the menu panels. Everything is built from plain
-- Roblox instances, no external UI library.
local M = {}

local refs = __require("services.refs")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

local order = setmetatable({}, { __mode = "k" })

local function track(parent, inst)
    local nextOrder = (order[parent] or 0) + 1
    order[parent] = nextOrder
    inst.LayoutOrder = nextOrder
end

function M.new(class, props, parent)
    local inst = Instance.new(class)
    for key, value in pairs(props or {}) do
        inst[key] = value
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

function M.corner(inst, radius)
    return M.new("UICorner", {
        CornerRadius = UDim.new(0, radius or 6),
    }, inst)
end

function M.stroke(inst, color, thickness)
    return M.new("UIStroke", {
        Color = color or colors.line,
        Thickness = thickness or 1,
    }, inst)
end

function M.padding(parent, value)
    local pad = value or theme.pad
    return M.new("UIPadding", {
        PaddingTop = UDim.new(0, pad),
        PaddingBottom = UDim.new(0, pad),
        PaddingLeft = UDim.new(0, pad),
        PaddingRight = UDim.new(0, pad),
    }, parent)
end

function M.list(parent, gap)
    return M.new("UIListLayout", {
        Padding = UDim.new(0, gap or theme.gap),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Left,
    }, parent)
end

function M.scroll(parent)
    local scroll = M.new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        ScrollBarImageColor3 = colors.line,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, parent)
    M.list(scroll, theme.gap)
    M.padding(scroll, theme.pad)
    return scroll
end

function M.label(parent, text, height, opts)
    opts = opts or {}
    local label = M.new("TextLabel", {
        Size = UDim2.new(1, 0, 0, height or 20),
        BackgroundTransparency = 1,
        Text = text or "",
        TextColor3 = opts.color or colors.text,
        TextXAlignment = opts.align or Enum.TextXAlignment.Left,
        TextYAlignment = opts.valign or Enum.TextYAlignment.Center,
        TextWrapped = opts.wrap == true,
        Font = opts.font or fonts.body,
        TextSize = opts.size or 12,
    }, parent)
    track(parent, label)
    return label
end

function M.section(parent, text)
    return M.label(parent, text, 22, {
        color = colors.accent2,
        font = fonts.bold,
        size = 12,
    })
end

function M.note(parent, text, height)
    return M.label(parent, text, height or 30, {
        color = colors.muted,
        size = 11,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })
end

local function clickable(button, onClick)
    button.MouseButton1Click:Connect(function()
        local ok, err = pcall(onClick)
        if not ok then
            warn("[server-dumb] menu click: " .. tostring(err))
        end
    end)
end

function M.button(parent, text, height, color, onClick)
    local button = M.new("TextButton", {
        Size = UDim2.new(1, 0, 0, height or 32),
        BackgroundColor3 = color or colors.button,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.text,
        Font = fonts.medium,
        TextSize = 13,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 6)
    track(parent, button)
    clickable(button, onClick)
    return button
end

function M.row(parent, height)
    local row = M.new("Frame", {
        Size = UDim2.new(1, 0, 0, height or 30),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)
    track(parent, row)
    return row
end

function M.listFrame(parent, gap)
    local frame = M.new("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)
    track(parent, frame)
    M.list(frame, gap or 4)
    return frame
end

function M.listButton(parent, text, height, color, onClick)
    local button = M.new("TextButton", {
        Size = UDim2.new(1, 0, 0, height or 30),
        BackgroundColor3 = color or colors.panel,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Font = fonts.medium,
        TextSize = 11,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 5)
    M.new("UIPadding", {
        PaddingLeft = UDim.new(0, 10),
        PaddingRight = UDim.new(0, 10),
    }, button)
    track(parent, button)
    clickable(button, onClick)
    return button
end

function M.smallButton(parent, text, position, size, color, onClick)
    local button = M.new("TextButton", {
        Size = size or UDim2.new(0, 64, 0, 24),
        Position = position or UDim2.new(1, -64, 0, 3),
        BackgroundColor3 = color or colors.button,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.text,
        Font = fonts.medium,
        TextSize = 11,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 4)
    clickable(button, onClick)
    return button
end

function M.toggle(parent, text, initial, onChanged)
    local row = M.row(parent, 30)
    local label = M.label(row, text, 30, {
        size = 12,
        color = colors.text,
    })
    label.Size = UDim2.new(1, -54, 1, 0)

    local trackFrame = M.new("Frame", {
        Size = UDim2.new(0, 44, 0, 22),
        Position = UDim2.new(1, -44, 0.5, -11),
        BackgroundColor3 = colors.button,
        BorderSizePixel = 0,
    }, row)
    M.corner(trackFrame, 11)

    local knob = M.new("Frame", {
        Size = UDim2.new(0, 18, 0, 18),
        Position = UDim2.new(0, 2, 0, 2),
        BackgroundColor3 = colors.text,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, trackFrame)
    M.corner(knob, 9)

    local value = false
    local function set(newValue, silent)
        value = newValue == true
        trackFrame.BackgroundColor3 = value and colors.accent or colors.button
        knob.Position = UDim2.new(0, value and 24 or 2, 0, 2)
        if not silent and onChanged then
            local ok, err = pcall(onChanged, value)
            if not ok then
                warn("[server-dumb] toggle: " .. tostring(err))
            end
        end
    end

    local click = M.new("TextButton", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 3,
    }, row)
    clickable(click, function()
        set(not value)
    end)

    set(initial == true, true)
    return {
        frame = row,
        get = function()
            return value
        end,
        set = set,
    }
end

function M.slider(parent, text, minValue, maxValue, initial, step, onChanged)
    local frame = M.new("Frame", {
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)
    track(parent, frame)

    M.label(frame, text, 18, {
        size = 12,
        color = colors.text,
    })

    local valueLabel = M.new("TextLabel", {
        Size = UDim2.new(0, 80, 0, 18),
        Position = UDim2.new(1, -80, 0, 0),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = colors.accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        Font = fonts.code,
        TextSize = 12,
    }, frame)

    local bar = M.new("Frame", {
        Size = UDim2.new(1, -8, 0, 8),
        Position = UDim2.new(0, 0, 0, 28),
        BackgroundColor3 = colors.panel2,
        BorderSizePixel = 0,
    }, frame)
    M.corner(bar, 4)

    local fill = M.new("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = colors.accent,
        BorderSizePixel = 0,
    }, bar)
    M.corner(fill, 4)

    local knob = M.new("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        Position = UDim2.new(0, -6, 0.5, -6),
        BackgroundColor3 = colors.text,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, bar)
    M.corner(knob, 6)

    local value = minValue
    local dragging = false

    local function set(newValue, silent)
        newValue = tonumber(newValue) or minValue
        newValue = math.max(minValue, math.min(maxValue, newValue))
        if step and step > 0 then
            newValue = minValue + math.floor((newValue - minValue) / step + 0.5) * step
            newValue = math.max(minValue, math.min(maxValue, newValue))
        end
        value = newValue
        local alpha = 0
        if maxValue > minValue then
            alpha = (value - minValue) / (maxValue - minValue)
        end
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, -6, 0.5, -6)
        valueLabel.Text = string.format("%d", math.floor(value + 0.5))
        if not silent and onChanged then
            local ok, err = pcall(onChanged, value)
            if not ok then
                warn("[server-dumb] slider: " .. tostring(err))
            end
        end
    end

    local function setFromX(x)
        local width = bar.AbsoluteSize.X
        if width <= 0 then
            return
        end
        local alpha = (x - bar.AbsolutePosition.X) / width
        alpha = math.max(0, math.min(1, alpha))
        set(minValue + (maxValue - minValue) * alpha)
    end

    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromX(input.Position.X)
        end
    end)

    local UIS = refs.UserInputService
    if UIS then
        UIS.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromX(input.Position.X)
            end
        end)
        UIS.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
    end

    set(initial or minValue, true)
    return {
        frame = frame,
        get = function()
            return value
        end,
        set = set,
    }
end

function M.textbox(parent, placeholder, initial, onDone)
    local box = M.new("TextBox", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = colors.panel,
        BorderSizePixel = 0,
        Text = initial or "",
        PlaceholderText = placeholder or "",
        PlaceholderColor3 = colors.muted,
        TextColor3 = colors.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ClearTextOnFocus = false,
        Font = fonts.code,
        TextSize = 12,
    }, parent)
    M.corner(box, 5)
    M.stroke(box, colors.line, 1)
    M.new("UIPadding", {
        PaddingLeft = UDim.new(0, 8),
        PaddingRight = UDim.new(0, 8),
    }, box)
    track(parent, box)
    box.FocusLost:Connect(function(enterPressed)
        if onDone then
            local ok, err = pcall(onDone, box.Text, enterPressed)
            if not ok then
                warn("[server-dumb] textbox: " .. tostring(err))
            end
        end
    end)
    return box
end

function M.tabButton(parent, text, x, width, onClick)
    local button = M.new("TextButton", {
        Size = UDim2.new(0, width, 1, 0),
        Position = UDim2.new(0, x, 0, 0),
        BackgroundColor3 = colors.button,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.muted,
        Font = fonts.medium,
        TextSize = 12,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 5)
    clickable(button, onClick)
    return {
        frame = button,
        setActive = function(active)
            button.BackgroundColor3 = active and colors.panel2 or colors.button
            button.TextColor3 = active and colors.text or colors.muted
            button.Font = active and fonts.bold or fonts.medium
        end,
    }
end

function M.clear(parent)
    local children = parent:GetChildren()
    for i = 1, #children do
        pcall(function()
            children[i]:Destroy()
        end)
    end
    order[parent] = 0
end

return M
end)

-- ============================================================
-- module: ui.tabs.capture
-- ============================================================
__define("ui.tabs.capture", function()
-- Capture tab: the main flow. Start, play, stop and save.
local M = {}

local env = __require("core.env")
local log = __require("core.log")
local capture = __require("capture.session")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    local cfg = ctx.cfg or {}

    local status = widgets.label(parent, "", 60, {
        font = fonts.code,
        size = 11,
        valign = Enum.TextYAlignment.Top,
    })

    local start = widgets.button(parent, "Start capture", 34, colors.accent, function()
        if capture.isActive() then
            log.info("menu: capture already running")
            return
        end
        local ok, root = pcall(capture.start, cfg)
        if ok then
            log.info("menu: capture on -> " .. tostring(root))
        else
            log.error("menu: capture failed: " .. tostring(root))
        end
    end)

    local stop = widgets.button(parent, "Stop & save", 34, colors.danger, function()
        if not capture.isActive() then
            log.info("menu: no active capture")
            return
        end
        local ok, root = pcall(capture.stop, cfg)
        if ok and root then
            log.info("menu: saved -> " .. tostring(root))
        elseif not ok then
            log.error("menu: save failed: " .. tostring(root))
        end
    end)

    widgets.button(parent, "Force export snapshot", 30, colors.button, function()
        local ok, root = pcall(capture.export, cfg)
        if ok then
            log.info("menu: exported -> " .. tostring(root))
        else
            log.error("menu: export failed: " .. tostring(root))
        end
    end)

    widgets.button(parent, "Copy output path", 30, colors.button, function()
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
        log.info("menu: path -> " .. tostring(path))
    end)

    local pathLabel = widgets.label(parent, "no capture yet", 34, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    widgets.section(parent, "Options")
    widgets.toggle(parent, "Remote spy while capturing", cfg.capture_spy ~= false, function(value)
        cfg.capture_spy = value
    end)
    widgets.toggle(parent, "Export files when stopped", cfg.export_on_stop ~= false, function(value)
        cfg.export_on_stop = value
    end)

    widgets.note(parent, "Start before you move. Streaming maps only send parts near the player, so climb the full route before stopping.", 34)

    if ctx.hooks and ctx.hooks.runDump then
        widgets.section(parent, "One-pass dump")
        widgets.button(parent, "Full dump now (slow)", 30, colors.button, function()
            local ok, err = pcall(ctx.hooks.runDump)
            if not ok then
                log.error("menu: dump failed: " .. tostring(err))
            end
        end)
        widgets.note(parent, "Walk the whole replicated tree once. Capture is better for streaming maps.", 24)
    end

    local function refresh()
        local stats = capture.stats()
        status.Text = string.format(
            "parts      %d\ncheckpoints %d\nplayers    %d\nremotes    %d\nscans %d   spy %s%s",
            stats.parts,
            stats.checkpoints,
            stats.players,
            stats.remotes,
            stats.scans,
            stats.spy and "ON" or "off",
            stats.truncated and "   TRUNCATED" or ""
        )
        if stats.active then
            start.Text = "Capture running..."
            start.BackgroundColor3 = colors.panel2
        else
            start.Text = "Start capture"
            start.BackgroundColor3 = colors.accent
        end
        stop.Active = stats.active
        local path = stats.exported or stats.root
        if path then
            pathLabel.Text = (stats.exported and "saved: " or "live: ") .. path
            pathLabel.TextColor3 = stats.exported and colors.accent or colors.muted
        else
            pathLabel.Text = "no capture yet"
            pathLabel.TextColor3 = colors.muted
        end
    end

    refresh()
    return refresh
end

return M
end)

-- ============================================================
-- module: ui.tabs.teleport
-- ============================================================
__define("ui.tabs.teleport", function()
-- Teleport tab: checkpoint list built from the live map and saved captures.
local M = {}

local env = __require("core.env")
local log = __require("core.log")
local teleport = __require("features.teleport")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    local filter = ""

    local status = widgets.label(parent, "scanning...", 32, {
        size = 11,
        color = colors.muted,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    local quick = widgets.row(parent, 30)
    widgets.smallButton(quick, "Basecamp", UDim2.new(0, 0, 0, 2), UDim2.new(0.25, -3, 0, 26), colors.button, function()
        local ok, err = teleport.teleportToName("BaseCamp")
        if not ok then
            log.warn("teleport: " .. tostring(err))
        end
    end)
    widgets.smallButton(quick, "Highest", UDim2.new(0.25, 3, 0, 2), UDim2.new(0.25, -6, 0, 26), colors.accent2, function()
        local record = teleport.highest()
        if not record then
            log.warn("teleport: no targets")
            return
        end
        local ok, err = teleport.teleportTo(record)
        if not ok then
            log.warn("teleport: " .. tostring(err))
        end
    end)
    widgets.smallButton(quick, "Aim", UDim2.new(0.5, 3, 0, 2), UDim2.new(0.25, -6, 0, 26), colors.button, function()
        local ok, err = teleport.teleportToAim(800)
        if not ok then
            log.warn("teleport: " .. tostring(err))
        end
    end)
    widgets.smallButton(quick, "Refresh", UDim2.new(0.75, 3, 0, 2), UDim2.new(0.25, -3, 0, 26), colors.button, function()
        teleport.refresh()
    end)

    widgets.textbox(parent, "filter by name or path, press Enter", "", function(text)
        filter = string.lower(text or "")
    end)

    local listFrame = widgets.listFrame(parent, 4)
    local lastKey = nil

    local function matches(record)
        if filter == "" then
            return true
        end
        local name = string.lower(record.name or "")
        local path = string.lower(record.path or "")
        return string.find(name, filter, 1, true) ~= nil or string.find(path, filter, 1, true) ~= nil
    end

    local function rebuild(force)
        local records = teleport.list(force)
        local visible = {}
        for i = 1, #records do
            if matches(records[i]) then
                visible[#visible + 1] = records[i]
            end
        end

        local parts = {}
        for i = 1, #visible do
            parts[#parts + 1] = visible[i].name .. "|" .. tostring(visible[i].source)
        end
        local key = table.concat(parts, ";")
        if key == lastKey then
            return
        end
        lastKey = key

        widgets.clear(listFrame)
        for i = 1, #visible do
            local record = visible[i]
            local label = string.format("%s   [%s]", record.name, tostring(record.source))
            local color = colors.panel
            local lower = string.lower(record.name)
            if lower == "basecamp" then
                color = colors.panel2
            elseif record.order >= 10000 then
                color = colors.accent2
            end
            widgets.listButton(listFrame, label, 30, color, function()
                local ok, err = teleport.teleportTo(record)
                if ok then
                    status.Text = "teleported to " .. tostring(record.name)
                    status.TextColor3 = colors.accent
                else
                    status.Text = "teleport failed: " .. tostring(err)
                    status.TextColor3 = colors.warning
                end
            end)
        end

        local liveCount, savedCount = 0, 0
        for i = 1, #records do
            if records[i].source == "saved" then
                savedCount = savedCount + 1
            else
                liveCount = liveCount + 1
            end
        end
        status.Text = string.format(
            "%d targets (%d live, %d saved). Peak and Summit parts are included.",
            #records,
            liveCount,
            savedCount
        )
        status.TextColor3 = colors.muted
    end

    widgets.button(parent, "Copy checkpoint list", 28, colors.button, function()
        local text = teleport.asText()
        if env.setclipboard then
            local ok = pcall(env.setclipboard, text)
            if ok then
                log.info("teleport: list copied")
                return
            end
        end
        log.info("teleport list:\n" .. text)
    end)

    widgets.note(parent, "Tip: click a row to move. The Aim button teleports to whatever the camera is pointing at.", 28)

    rebuild(true)
    return function()
        rebuild(false)
    end
end

return M
end)

-- ============================================================
-- module: ui.tabs.movement
-- ============================================================
__define("ui.tabs.movement", function()
-- Movement tab: speed, jump, fly, noclip, fullbright.
local M = {}

local log = __require("core.log")
local movement = __require("features.movement")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    movement.setup()
    local snap = movement.snapshot()

    local status = widgets.label(parent, "", 34, {
        font = fonts.code,
        size = 11,
        color = colors.muted,
        valign = Enum.TextYAlignment.Top,
    })

    widgets.section(parent, "Speed")
    widgets.slider(parent, "WalkSpeed", 8, 300, snap.walkSpeed, 1, function(value)
        movement.setWalkSpeed(value)
    end)
    widgets.slider(parent, "JumpPower", 20, 500, snap.jumpPower, 1, function(value)
        movement.setJumpPower(value)
    end)
    widgets.slider(parent, "FlySpeed", 10, 300, snap.flySpeed, 1, function(value)
        movement.setFlySpeed(value)
    end)

    widgets.section(parent, "Toggles")
    widgets.toggle(parent, "Infinite jump", snap.infiniteJump, function(value)
        movement.setInfiniteJump(value)
    end)
    local flyToggle
    flyToggle = widgets.toggle(parent, "Fly (WASD + Space/Ctrl)", snap.fly, function(value)
        local ok, err = movement.setFly(value)
        if not ok then
            log.warn("fly: " .. tostring(err))
            if flyToggle then
                flyToggle.set(false, true)
            end
        end
    end)
    widgets.toggle(parent, "Noclip", snap.noclip, function(value)
        movement.setNoclip(value)
    end)
    widgets.toggle(parent, "Fullbright", snap.fullbright, function(value)
        local ok, err = movement.setFullbright(value)
        if not ok then
            log.warn("fullbright: " .. tostring(err))
        end
    end)
    widgets.toggle(parent, "Anti-AFK", snap.antiAfk, function(value)
        movement.setAntiAfk(value)
    end)

    widgets.button(parent, "Reset character", 30, colors.button, function()
        local ok, err = movement.resetCharacter()
        if not ok then
            log.warn("reset: " .. tostring(err))
        end
    end)

    widgets.note(parent, "Fly: W/A/S/D to move, Space to rise, LeftShift or LeftCtrl to sink. Values reapply after respawn.", 34)

    local function refresh()
        local now = movement.snapshot()
        local pos = now.position
        status.Text = string.format(
            "current: ws %s | jump %s | fly %s\nposition: %s",
            tostring(math.floor((now.currentWalkSpeed or 0) + 0.5)),
            tostring(math.floor((now.currentJumpPower or 0) + 0.5)),
            now.fly and "ON" or "off",
            pos and string.format("%.0f, %.0f, %.0f", pos.X, pos.Y, pos.Z) or "no character"
        )
    end

    refresh()
    return refresh
end

return M
end)

-- ============================================================
-- module: ui.tabs.players
-- ============================================================
__define("ui.tabs.players", function()
-- Players tab: distance, teleport and spectate.
local M = {}

local log = __require("core.log")
local playerTools = __require("features.player_tools")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    local status = widgets.label(parent, "", 28, {
        size = 11,
        color = colors.muted,
    })

    local top = widgets.row(parent, 28)
    widgets.smallButton(top, "Unspectate", UDim2.new(0, 0, 0, 1), UDim2.new(1, 0, 0, 26), colors.button, function()
        playerTools.unspectate()
    end)

    local listFrame = widgets.listFrame(parent, 4)
    local rows = {}
    local lastNameKey = nil

    local function playerLine(record)
        local bits = {
            record.display_name or record.name,
            "(@" .. tostring(record.name) .. ")",
        }
        if record.is_local then
            bits[#bits + 1] = "YOU"
        end
        if record.distance then
            bits[#bits + 1] = tostring(record.distance) .. "m"
        end
        if record.health then
            bits[#bits + 1] = "HP " .. tostring(record.health)
        end
        return table.concat(bits, "  ")
    end

    local function rebuild(records)
        local parts = {}
        for i = 1, #records do
            parts[#parts + 1] = records[i].name
        end
        local key = table.concat(parts, ",")
        if key == lastNameKey then
            return
        end
        lastNameKey = key
        widgets.clear(listFrame)
        rows = {}

        for i = 1, #records do
            local record = records[i]
            local row = widgets.row(listFrame, 34)
            local label = widgets.label(row, "", 34, {
                size = 11,
                color = record.is_local and colors.accent or colors.text,
            })
            label.Size = UDim2.new(1, -140, 1, 0)

            local watch = widgets.smallButton(row, "Watch", UDim2.new(1, -138, 0, 4), UDim2.new(0, 66, 0, 26), colors.button, function()
                if playerTools.spectating() == record.name then
                    playerTools.unspectate()
                else
                    local ok, err = playerTools.spectate(record.name)
                    if not ok then
                        log.warn("spectate: " .. tostring(err))
                    end
                end
            end)

            widgets.smallButton(row, "TP", UDim2.new(1, -68, 0, 4), UDim2.new(0, 64, 0, 26), colors.accent2, function()
                local ok, err = playerTools.teleportTo(record.name)
                if not ok then
                    log.warn("player tp: " .. tostring(err))
                end
            end)

            rows[record.name] = {
                label = label,
                watch = watch,
                record = record,
            }
        end
    end

    local function refresh()
        local records = playerTools.list()
        rebuild(records)
        for i = 1, #records do
            local record = records[i]
            local row = rows[record.name]
            if row then
                row.label.Text = playerLine(record)
                row.watch.Text = playerTools.spectating() == record.name and "Stop" or "Watch"
            end
        end
        local spectating = playerTools.spectating()
        status.Text = string.format(
            "%d players%s",
            #records,
            spectating and ("  |  watching " .. tostring(spectating)) or ""
        )
    end

    refresh()
    return refresh
end

return M
end)

-- ============================================================
-- module: ui.tabs.remotes
-- ============================================================
__define("ui.tabs.remotes", function()
-- Remotes tab: registry, live spy feed, and a small client-side caller.
local M = {}

local json = __require("core.json")
local log = __require("core.log")
local remoteTools = __require("features.remote_tools")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

local function shortPath(path)
    local text = tostring(path or "")
    text = text:gsub("^ReplicatedStorage%.", "")
    text = text:gsub("^ReplicatedFirst%.", "")
    return text
end

local function resultText(value)
    if value == nil then
        return "ok (no return value)"
    end
    if type(value) == "table" then
        local ok, text = pcall(json.encode, value, false)
        if ok then
            if #text > 400 then
                return "ok: " .. text:sub(1, 397) .. "..."
            end
            return "ok: " .. text
        end
    end
    local text = tostring(value)
    if #text > 400 then
        text = text:sub(1, 397) .. "..."
    end
    return "ok: " .. text
end

function M.build(parent, ctx)
    local filter = ""
    local selectedPath = nil
    local selectedClass = nil
    local lastKey = nil

    local status = widgets.label(parent, "", 26, {
        size = 11,
        color = colors.muted,
    })

    local spyToggle
    spyToggle = widgets.toggle(parent, "Remote spy", remoteTools.spyActive(), function(value)
        if value then
            local ok, err = remoteTools.startSpy()
            if not ok then
                log.warn("spy: " .. tostring(err))
                spyToggle.set(false, true)
            end
        else
            remoteTools.stopSpy()
        end
    end)

    local feed = widgets.label(parent, "spy off", 150, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
        valign = Enum.TextYAlignment.Top,
    })

    widgets.button(parent, "Clear feed", 26, colors.button, function()
        remoteTools.clearRecent()
    end)

    widgets.section(parent, "Registry")
    widgets.textbox(parent, "filter remotes, press Enter", "", function(text)
        filter = string.lower(text or "")
    end)

    widgets.button(parent, "Refresh registry", 26, colors.button, function()
        remoteTools.refresh()
    end)

    local listFrame = widgets.listFrame(parent, 3)

    widgets.section(parent, "Selected remote")
    local selectedLabel = widgets.label(parent, "none - click a row above", 34, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
    })
    widgets.button(parent, "Copy selected path", 26, colors.button, function()
        if not selectedPath then
            log.warn("remote: nothing selected")
            return
        end
        local ok, err = remoteTools.copy(selectedPath)
        if not ok then
            log.warn("clipboard: " .. tostring(err))
        end
    end)

    widgets.note(parent, "Arguments are a JSON array, for example [] or [1, \"text\"]. Method follows the remote class. Calls run from your client and may be rejected by the server.", 40)
    local argsBox = widgets.textbox(parent, "[]", "[]", nil)
    local callButton = widgets.button(parent, "Call selected remote", 30, colors.accent2, function() end)
    local resultLabel = widgets.label(parent, "", 36, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    callButton.MouseButton1Click:Connect(function()
        if not selectedPath then
            log.warn("remote: nothing selected")
            return
        end
        local ok, result = remoteTools.call(selectedPath, argsBox.Text)
        if ok then
            log.info("remote: " .. tostring(selectedPath) .. " -> " .. tostring(result))
        else
            log.warn("remote: " .. tostring(result))
        end
        resultLabel.Text = ok and resultText(result) or ("error: " .. tostring(result))
        resultLabel.TextColor3 = ok and colors.accent or colors.warning
    end)

    local function rebuild(force)
        local list = remoteTools.list(force)
        local visible = {}
        for i = 1, #list do
            local remote = list[i]
            if filter == "" then
                visible[#visible + 1] = remote
            else
                local name = string.lower(remote.name or "")
                local path = string.lower(remote.path or "")
                if string.find(name, filter, 1, true) or string.find(path, filter, 1, true) then
                    visible[#visible + 1] = remote
                end
            end
        end

        local key = tostring(#list) .. "|" .. tostring(#visible) .. "|" .. filter .. "|" .. tostring(selectedPath)
        if key == lastKey then
            return
        end
        lastKey = key
        widgets.clear(listFrame)

        for i = 1, #visible do
            local remote = visible[i]
            local kind = remote.class == "RemoteFunction" and "RF" or "RE"
            local isSelected = remote.path == selectedPath
            local button = widgets.listButton(
                listFrame,
                string.format("%s  %s   %s", kind, tostring(remote.name), shortPath(remote.path)),
                24,
                isSelected and colors.accent2 or colors.panel,
                function()
                    selectedPath = remote.path
                    selectedClass = remote.class
                    selectedLabel.Text = string.format("%s\n%s", tostring(remote.name), tostring(remote.path))
                    selectedLabel.TextColor3 = colors.text
                    remoteTools.copy(remote.path)
                    lastKey = nil
                    rebuild(false)
                end
            )
            button.TextSize = 10
        end

        status.Text = string.format(
            "%d remotes | %d shown%s",
            #list,
            #visible,
            selectedClass and (" | selected: " .. tostring(selectedClass)) or ""
        )
    end

    local function refreshFeed()
        local active = remoteTools.spyActive()
        spyToggle.set(active, true)
        if not active then
            feed.Text = "spy off\nStart a capture or turn Remote spy on.\n\nCalls will appear here, newest first."
            feed.TextColor3 = colors.muted
            return
        end
        local list = remoteTools.recent(10)
        local lines = {}
        for i = 1, #list do
            lines[#lines + 1] = remoteTools.describe(list[i])
        end
        if #lines == 0 then
            feed.Text = "spy on, waiting for calls..."
        else
            feed.Text = table.concat(lines, "\n")
        end
        feed.TextColor3 = colors.text
    end

    local function refresh()
        rebuild(false)
        refreshFeed()
    end

    rebuild(true)
    refreshFeed()
    return refresh
end

return M
end)

-- ============================================================
-- module: ui.tabs.info
-- ============================================================
__define("ui.tabs.info", function()
-- Info tab: identity, output path, copy helpers, rejoin and unload.
local M = {}

local config = __require("config")
local env = __require("core.env")
local log = __require("core.log")
local capture = __require("capture.session")
local refs = __require("services.refs")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

local function copy(value, label)
    local text = tostring(value or "")
    if env.setclipboard then
        local ok = pcall(env.setclipboard, text)
        if ok then
            log.info("menu: " .. label .. " copied")
            return
        end
    end
    log.info("menu: " .. label .. " -> " .. text)
end

function M.build(parent, ctx)
    local cfg = ctx.cfg or {}
    local info = widgets.label(parent, "", 150, {
        font = fonts.code,
        size = 11,
        color = colors.text,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    local row1 = widgets.row(parent, 28)
    widgets.smallButton(row1, "Copy PlaceId", UDim2.new(0, 0, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.button, function()
        copy(game.PlaceId, "PlaceId")
    end)
    widgets.smallButton(row1, "Copy JobId", UDim2.new(0.5, 3, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.button, function()
        copy(game.JobId, "JobId")
    end)

    local row2 = widgets.row(parent, 28)
    widgets.smallButton(row2, "Copy dump path", UDim2.new(0, 0, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.button, function()
        local stats = capture.stats()
        copy(stats.exported or stats.root or "", "dump path")
    end)
    widgets.smallButton(row2, "Rejoin server", UDim2.new(0.5, 3, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.accent2, function()
        local TeleportService = refs.TeleportService
        local Players = refs.Players
        local player = Players and Players.LocalPlayer
        if not TeleportService or not player then
            log.warn("rejoin: TeleportService unavailable")
            return
        end
        local ok, err = pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
        end)
        if not ok then
            log.warn("rejoin: " .. tostring(err))
        end
    end)

    widgets.button(parent, "Unload menu (capture keeps its files)", 30, colors.danger, function()
        if ctx.menu and ctx.menu.destroy then
            ctx.menu.destroy()
        end
    end)

    widgets.note(parent, "The menu can be hidden with " .. tostring(cfg.menu_key or "RightShift") .. " and reopened from the small SD button.", 28)
    widgets.note(parent, "Only replicated client data is readable. ServerScriptService and ServerStorage never reach this client.", 30)

    local function refresh()
        local stats = capture.stats()
        local Players = refs.Players
        local count = 0
        if Players then
            local ok, list = pcall(function()
                return Players:GetPlayers()
            end)
            if ok and type(list) == "table" then
                count = #list
            end
        end
        local streaming = false
        pcall(function()
            streaming = workspace.StreamingEnabled == true
        end)
        info.Text = string.format(
            "version   %s\nplace     %s\ngame      %s\njob       %s\nexecutor  %s\nstreaming %s | players %d\ncapture   %s\nroot      %s",
            tostring(config.version),
            tostring(game.PlaceId),
            tostring(game.GameId),
            tostring(game.JobId),
            tostring(env.executorName),
            streaming and "on" or "off",
            count,
            stats.active and "running" or "idle",
            tostring(stats.exported or stats.root or "none")
        )
    end

    refresh()
    return refresh
end

return M
end)

-- ============================================================
-- module: ui.menu
-- ============================================================
__define("ui.menu", function()
-- Full in-game menu: capture, teleport, movement, players, remotes and info.
-- The window is built once and can be hidden with the configured key or the
-- small floating button. Capture keeps running while the menu is hidden.
local M = {}

local config = __require("config")
local env = __require("core.env")
local log = __require("core.log")
local sched = __require("core.sched")
local capture = __require("capture.session")
local teleport = __require("features.teleport")
local movement = __require("features.movement")
local refs = __require("services.refs")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")
local captureTab = __require("ui.tabs.capture")
local teleportTab = __require("ui.tabs.teleport")
local movementTab = __require("ui.tabs.movement")
local playersTab = __require("ui.tabs.players")
local remotesTab = __require("ui.tabs.remotes")
local infoTab = __require("ui.tabs.info")

local colors = theme.colors
local fonts = theme.fonts

local TABS = {
    { key = "capture", label = "Capture", build = captureTab.build },
    { key = "teleport", label = "Teleport", build = teleportTab.build },
    { key = "movement", label = "Movement", build = movementTab.build },
    { key = "players", label = "Players", build = playersTab.build },
    { key = "remotes", label = "Remotes", build = remotesTab.build },
    { key = "info", label = "Info", build = infoTab.build },
}

local state = {
    gui = nil,
    window = nil,
    content = nil,
    status = nil,
    pill = nil,
    tabs = {},
    buttons = {},
    active = 1,
    cfg = nil,
    hooks = nil,
    keyConn = nil,
    refreshLoop = false,
}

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

local function viewportSize()
    local Workspace = refs.Workspace
    local camera = Workspace and Workspace.CurrentCamera
    local size = camera and camera.ViewportSize
    if size and size.X and size.Y and size.X > 0 and size.Y > 0 then
        return size
    end
    return { X = 1280, Y = 720 }
end

local function updateStatus()
    if not state.status then
        return
    end
    local stats = capture.stats()
    local tab = TABS[state.active]
    local key = tostring((state.cfg and state.cfg.menu_key) or "RightShift")
    state.status.Text = string.format(
        "%s toggle  |  %s  |  %s  |  parts %d  cp %d",
        key,
        tab and tab.label or "?",
        stats.active and "capturing" or "idle",
        stats.parts,
        stats.checkpoints
    )
    state.status.TextColor3 = stats.active and colors.accent or colors.muted
end

local function selectTab(index)
    if not state.tabs[index] then
        return
    end
    state.active = index
    for i = 1, #state.tabs do
        local tab = state.tabs[i]
        if tab.panel then
            tab.panel.Visible = i == index
        end
        if tab.button then
            tab.button.setActive(i == index)
        end
    end
    local tab = state.tabs[index]
    if tab and tab.refresh then
        local ok, err = pcall(tab.refresh)
        if not ok then
            log.warn("menu: " .. tostring(tab.def.key) .. " refresh: " .. tostring(err))
        end
    end
    updateStatus()
end

local function buildTabBar(parent, width)
    local bar = widgets.new("Frame", {
        Size = UDim2.new(1, 0, 0, 56),
        Position = UDim2.new(0, 0, 0, 38),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)

    local columnWidth = math.floor((width - 32) / 3)
    local rows = {
        { 2, 1 },
        { 30, 4 },
    }
    for rowIndex = 1, #rows do
        local y = rows[rowIndex][1]
        local first = rows[rowIndex][2]
        local row = widgets.new("Frame", {
            Size = UDim2.new(1, 0, 0, 24),
            Position = UDim2.new(0, 12, 0, y),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
        }, bar)
        for column = 0, 2 do
            local tabIndex = first + column
            local def = TABS[tabIndex]
            if def then
                local button = widgets.tabButton(row, def.label, column * (columnWidth + 4), columnWidth, function()
                    selectTab(tabIndex)
                end)
                state.buttons[tabIndex] = button
            end
        end
    end
    return bar
end

local function makeDraggable(header, window)
    local dragging = false
    local dragStart = nil
    local startPosition = nil

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = window.Position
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
            window.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end)
end

local function buildWindow(parent, cfg, hooks)
    local viewport = viewportSize()
    local width = math.max(320, math.min(580, (viewport.X or 1280) - 32))
    local height = math.max(280, math.min(440, (viewport.Y or 720) - 80))

    pcall(function()
        local old = parent:FindFirstChild("server-dumb-menu")
        if old then
            old:Destroy()
        end
    end)

    local gui = widgets.new("ScreenGui", {
        Name = "server-dumb-menu",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 9999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, parent)

    local window = widgets.new("Frame", {
        Name = "Main",
        Size = UDim2.fromOffset(width, height),
        Position = UDim2.new(0.5, -math.floor(width / 2), 0.5, -math.floor(height / 2)),
        BackgroundColor3 = colors.bg,
        BorderSizePixel = 0,
        ClipsDescendants = false,
    }, gui)
    widgets.corner(window, 10)
    widgets.stroke(window, colors.line, 1)

    local header = widgets.new("Frame", {
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = colors.panel,
        BorderSizePixel = 0,
        Active = true,
    }, window)
    widgets.corner(header, 10)

    widgets.label(header, "server-dumb  v" .. tostring(config.version), 34, {
        size = 13,
        font = fonts.bold,
    }).Size = UDim2.new(1, -80, 1, 0)
    local title = widgets.label(header, "capture + tools", 34, {
        size = 10,
        color = colors.muted,
        align = Enum.TextXAlignment.Right,
    })
    title.Size = UDim2.new(0, 120, 1, 0)
    title.Position = UDim2.new(1, -162, 0, 0)

    widgets.smallButton(header, "-", UDim2.new(1, -32, 0, 4), UDim2.new(0, 26, 0, 26), colors.button, function()
        M.hide()
    end)

    buildTabBar(window, width)

    local content = widgets.new("Frame", {
        Size = UDim2.new(1, 0, 1, -120),
        Position = UDim2.new(0, 0, 0, 98),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, window)

    local status = widgets.new("TextLabel", {
        Size = UDim2.new(1, -16, 0, 14),
        Position = UDim2.new(0, 8, 1, -20),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = colors.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Font = fonts.code,
        TextSize = 10,
    }, window)

    local pill = widgets.new("TextButton", {
        Name = "server-dumb-pill",
        Size = UDim2.fromOffset(44, 44),
        Position = UDim2.new(1, -64, 0, 20),
        BackgroundColor3 = colors.accent,
        BorderSizePixel = 0,
        Text = "SD",
        TextColor3 = colors.bg,
        Font = fonts.bold,
        TextSize = 14,
        Visible = false,
        AutoButtonColor = true,
    }, gui)
    widgets.corner(pill, 10)
    widgets.stroke(pill, colors.line, 1)

    makeDraggable(header, window)

    state.gui = gui
    state.window = window
    state.content = content
    state.status = status
    state.pill = pill

    local ctx = {
        cfg = cfg,
        hooks = hooks or {},
        menu = M,
    }

    for i = 1, #TABS do
        local def = TABS[i]
        local panel = widgets.scroll(content)
        panel.Name = "tab-" .. def.key
        panel.Visible = i == 1

        local ok, refresh = pcall(def.build, panel, ctx)
        if not ok then
            widgets.label(panel, def.label .. " tab failed:\n" .. tostring(refresh), 80, {
                color = colors.danger,
                size = 11,
                wrap = true,
                valign = Enum.TextYAlignment.Top,
            })
            refresh = nil
        end
        state.tabs[i] = {
            def = def,
            panel = panel,
            refresh = refresh,
            button = state.buttons[i],
        }
    end

    pill.MouseButton1Click:Connect(function()
        M.show()
    end)

    selectTab(1)
    return true
end

function M.open(cfg, hooks)
    if state.gui then
        M.show()
        return true
    end

    cfg = cfg or {}
    local merged = cfg
    if not merged.version then
        merged = {}
        for key, value in pairs(config.defaults) do
            merged[key] = value
        end
        for key, value in pairs(cfg) do
            merged[key] = value
        end
    end

    state.cfg = merged
    state.hooks = hooks or {}
    teleport.setConfig(merged)
    movement.setup()

    local parent = targetGui()
    if not parent then
        return false, "no PlayerGui or CoreGui"
    end

    local ok, err = pcall(buildWindow, parent, merged, state.hooks)
    if not ok then
        local broken = state.gui
        state.gui = nil
        state.window = nil
        state.content = nil
        state.status = nil
        state.pill = nil
        state.tabs = {}
        state.buttons = {}
        if broken then
            pcall(function()
                broken:Destroy()
            end)
        end
        return false, tostring(err)
    end

    local UIS = refs.UserInputService
    if UIS and not state.keyConn then
        state.keyConn = UIS.InputBegan:Connect(function(input, processed)
            if processed then
                return
            end
            local okKey, key = pcall(function()
                return Enum.KeyCode[tostring((state.cfg and state.cfg.menu_key) or "RightShift")]
            end)
            if okKey and key and input.KeyCode == key then
                M.toggle()
            end
        end)
    end

    if not state.refreshLoop then
        state.refreshLoop = true
        sched.spawn(function()
            while state.gui do
                if state.window and state.window.Visible then
                    local tab = state.tabs[state.active]
                    if tab and tab.refresh then
                        local okRefresh, errRefresh = pcall(tab.refresh)
                        if not okRefresh then
                            log.warn("menu refresh: " .. tostring(errRefresh))
                        end
                    end
                    pcall(updateStatus)
                end
                sched.wait(1)
            end
            state.refreshLoop = false
        end)
    end

    M.show()
    return true
end

function M.hide()
    if state.window then
        state.window.Visible = false
    end
    if state.pill then
        state.pill.Visible = true
    end
end

function M.show()
    if state.window then
        state.window.Visible = true
    end
    if state.pill then
        state.pill.Visible = false
    end
    selectTab(state.active)
end

function M.close()
    M.hide()
end

function M.toggle()
    if not state.gui then
        return M.open(state.cfg, state.hooks)
    end
    if state.window and state.window.Visible then
        M.hide()
    else
        M.show()
    end
end

function M.isOpen()
    return state.window ~= nil and state.window.Visible == true
end

function M.isBuilt()
    return state.gui ~= nil
end

function M.destroy()
    if state.keyConn then
        pcall(function()
            state.keyConn:Disconnect()
        end)
        state.keyConn = nil
    end
    local gui = state.gui
    state.gui = nil
    state.window = nil
    state.content = nil
    state.status = nil
    state.pill = nil
    state.tabs = {}
    state.buttons = {}
    state.active = 1
    if gui then
        pcall(function()
            gui:Destroy()
        end)
    end
    log.info("menu destroyed")
    return true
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
local teleport = __require("features.teleport")
local movement = __require("features.movement")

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

local function menuHooks(cfg)
    local dumpCfg = copy(cfg)
    dumpCfg.menu = false
    return {
        runDump = function()
            return M.run(dumpCfg)
        end,
    }
end

function M.run(userConfig)
    local started = os.clock()
    local cfg = makeConfig(userConfig)
    log.setLevel(cfg.verbose and 2 or 1)

    if cfg.menu ~= false then
        local okOpen, opened, menuErr = pcall(menu.open, cfg, menuHooks(cfg))
        if okOpen and opened then
            print("[server-dumb] menu ready | capture, teleport, movement, players, remotes")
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
    local merged = makeConfig(cfg)
    teleport.setConfig(merged)
    return menu.open(merged, menuHooks(merged))
end

function M.toggleMenu(cfg)
    if menu.isBuilt() then
        return menu.toggle()
    end
    return M.openMenu(cfg)
end

function M.hideMenu()
    return menu.hide()
end

function M.destroyMenu()
    return menu.destroy()
end

function M.menuOpen()
    return menu.isOpen()
end

function M.listCheckpoints(force)
    return teleport.list(force)
end

function M.teleportTo(name)
    return teleport.teleportToName(name)
end

function M.setWalkSpeed(value)
    return movement.setWalkSpeed(value)
end

function M.setJumpPower(value)
    return movement.setJumpPower(value)
end

function M.startCapture(cfg)
    return capture.start(makeConfig(cfg))
end

function M.stopCapture(cfg)
    if cfg == nil then
        return capture.stop()
    end
    return capture.stop(makeConfig(cfg))
end

function M.exportCapture(cfg)
    if cfg == nil then
        return capture.export()
    end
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

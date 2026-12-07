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

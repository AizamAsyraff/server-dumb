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

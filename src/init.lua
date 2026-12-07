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

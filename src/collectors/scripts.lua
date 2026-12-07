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

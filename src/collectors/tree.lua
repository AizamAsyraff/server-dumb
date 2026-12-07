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

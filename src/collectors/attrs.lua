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

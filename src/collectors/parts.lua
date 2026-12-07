-- BasePart geometry dump. Flat JSON, one record per part, rounded numbers.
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

function M.collect(nodes, cfg)
    local out = {}
    local truncated = false
    local maxParts = cfg.max_parts or 60000

    for i = 1, #nodes do
        local inst = nodes[i]
        local class = util.classOf(inst)
        if class ~= "Terrain" and util.isa(inst, "BasePart") then
            if #out >= maxParts then
                truncated = true
                break
            end
            local pos, rot = readCFrame(inst)
            local size = util.safeGet(inst, "Size", nil)
            local color = util.safeGet(inst, "Color", nil)
            out[#out + 1] = {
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
        sched.maybeYield(cfg.yield_every)
    end

    return out, truncated
end

return M

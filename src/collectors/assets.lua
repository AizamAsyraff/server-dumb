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

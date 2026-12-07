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

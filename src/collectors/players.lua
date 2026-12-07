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

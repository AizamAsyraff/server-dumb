-- Identity and environment metadata for the current place.
local M = {}

local refs = __require("services.refs")
local util = __require("core.util")

function M.collect()
    local Players = refs.Players
    local Workspace = refs.Workspace
    local playerCount = 0
    local maxPlayers = 0
    local localPlayer = {}

    if Players then
        local ok, list = pcall(function()
            return Players:GetPlayers()
        end)
        if ok and type(list) == "table" then
            playerCount = #list
        end
        maxPlayers = util.safeGet(Players, "MaxPlayers", 0)
        local lp = Players.LocalPlayer
        if lp then
            localPlayer = {
                name = util.safeGet(lp, "Name", "?"),
                display_name = util.safeGet(lp, "DisplayName", "?"),
                user_id = util.safeGet(lp, "UserId", 0),
            }
        end
    end

    local camera = nil
    if Workspace then
        camera = util.safeGet(Workspace, "CurrentCamera", nil)
    end

    local cameraPosition = nil
    if camera then
        local cf = util.safeGet(camera, "CFrame", nil)
        if cf then
            cameraPosition = util.vectorToTable(util.safeGet(cf, "Position", nil))
        end
    end

    return {
        place_id = util.safeGet(game, "PlaceId", 0),
        game_id = util.safeGet(game, "GameId", 0),
        job_id = util.safeGet(game, "JobId", ""),
        place_version = util.safeGet(game, "PlaceVersion", 0),
        creator_id = util.safeGet(game, "CreatorId", 0),
        creator_type = tostring(util.safeGet(game, "CreatorType", "Unknown")),
        player_count = playerCount,
        max_players = maxPlayers,
        local_player = localPlayer,
        streaming_enabled = util.safeGet(Workspace or {}, "StreamingEnabled", false),
        gravity = util.vectorToTable(util.safeGet(Workspace or {}, "Gravity", nil)),
        camera_position = cameraPosition,
    }
end

return M

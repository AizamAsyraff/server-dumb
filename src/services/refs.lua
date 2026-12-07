-- Service references resolved once and guarded. Server-only services are
-- intentionally absent; they do not exist on the client.
local M = {}

local function service(name)
    local ok, value = pcall(function()
        return game:GetService(name)
    end)
    if ok then
        return value
    end
    return nil
end

M.Players = service("Players")
M.Workspace = service("Workspace")
M.ReplicatedStorage = service("ReplicatedStorage")
M.ReplicatedFirst = service("ReplicatedFirst")
M.Lighting = service("Lighting")
M.CollectionService = service("CollectionService")
M.SoundService = service("SoundService")
M.HttpService = service("HttpService")
M.RunService = service("RunService")
M.Teams = service("Teams")
M.UserInputService = service("UserInputService")
M.TweenService = service("TweenService")
M.TeleportService = service("TeleportService")
M.VirtualUser = service("VirtualUser")
M.GuiService = service("GuiService")

return M

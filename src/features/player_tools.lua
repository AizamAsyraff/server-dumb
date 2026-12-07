-- Player list helpers for the menu: distance, teleport, spectate.
local M = {}

local refs = __require("services.refs")
local capture = __require("capture.session")

local state = {
    spectating = nil,
}

local function localPlayer()
    local Players = refs.Players
    return Players and Players.LocalPlayer or nil
end

local function rootOf(player)
    local character = player and player.Character
    if not character then
        return nil
    end
    return character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
end

local function localRoot()
    return rootOf(localPlayer())
end

function M.list()
    local Players = refs.Players
    if not Players then
        return {}
    end
    local ok, list = pcall(function()
        return Players:GetPlayers()
    end)
    if not ok or type(list) ~= "table" then
        return {}
    end

    local me = localPlayer()
    local myRoot = localRoot()
    local out = {}
    for i = 1, #list do
        local player = list[i]
        local character = player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid") or nil
        local root = rootOf(player)
        local record = {
            name = player.Name,
            display_name = player.DisplayName,
            user_id = player.UserId,
            is_local = player == me,
            health = hum and math.floor(hum.Health + 0.5) or nil,
            max_health = hum and math.floor(hum.MaxHealth + 0.5) or nil,
        }
        if root and myRoot then
            record.distance = math.floor((root.Position - myRoot.Position).Magnitude + 0.5)
        end
        if root then
            record.position = root.Position
        end
        out[#out + 1] = record
    end
    table.sort(out, function(a, b)
        if a.is_local ~= b.is_local then
            return a.is_local
        end
        return string.lower(a.name) < string.lower(b.name)
    end)
    return out
end

function M.find(name)
    local wanted = string.lower(tostring(name))
    local list = M.list()
    for i = 1, #list do
        local record = list[i]
        if string.lower(record.name) == wanted or string.lower(record.display_name) == wanted then
            return record
        end
    end
    return nil
end

function M.teleportTo(name)
    local Players = refs.Players
    local record = M.find(name)
    if not Players or not record then
        return false, "player not found"
    end
    local player = Players:FindFirstChild(record.name)
    local targetRoot = rootOf(player)
    if not targetRoot then
        return false, "target has no character"
    end
    local me = localPlayer()
    local character = me and me.Character
    local root = localRoot()
    if not character or not root then
        return false, "character not loaded"
    end
    local goal = CFrame.new(targetRoot.Position + Vector3.new(0, 2, 0))
    local ok = pcall(function()
        character:PivotTo(goal)
    end)
    if not ok then
        local okRoot = pcall(function()
            root.CFrame = goal
        end)
        if not okRoot then
            return false, "teleport rejected"
        end
    end
    pcall(function()
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    return true
end

function M.spectate(name)
    local Players = refs.Players
    local Workspace = refs.Workspace
    if not Players or not Workspace then
        return false, "services missing"
    end
    local player = Players:FindFirstChild(tostring(name))
    local character = player and player.Character
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    local camera = Workspace.CurrentCamera
    if not hum or not camera then
        return false, "target has no humanoid"
    end
    camera.CameraSubject = hum
    state.spectating = player.Name
    return true
end

function M.unspectate()
    local Workspace = refs.Workspace
    local camera = Workspace and Workspace.CurrentCamera
    local character = localPlayer() and localPlayer().Character
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if camera and hum then
        camera.CameraSubject = hum
    end
    state.spectating = nil
    return true
end

function M.spectating()
    return state.spectating
end

function M.names()
    local list = M.list()
    local out = {}
    for i = 1, #list do
        out[#out + 1] = list[i].name
    end
    return out
end

-- Kept for parity with the capture tab, which wants a quick count without
-- rebuilding the whole list.
function M.count()
    local stats = capture.stats()
    return stats.players
end

return M

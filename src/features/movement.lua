-- Movement helpers used by the menu: speed, jump, fly, noclip, fullbright.
-- Every hook is lazy: nothing is connected until a feature is enabled.
local M = {}

local refs = __require("services.refs")
local log = __require("core.log")
local sched = __require("core.sched")

local state = {
    walkSpeed = 16,
    jumpPower = 50,
    flySpeed = 60,
    infiniteJump = false,
    fly = false,
    noclip = false,
    fullbright = false,
    antiAfk = false,
    touchedWalk = false,
    touchedJump = false,
    charConn = nil,
    inputConn = nil,
    stepConn = nil,
    flyConn = nil,
    flyBody = nil,
    flyHum = nil,
    antiAfkRunning = false,
    noclipSaved = {},
    lightingSaved = nil,
}

local function localPlayer()
    local Players = refs.Players
    return Players and Players.LocalPlayer or nil
end

local function character()
    local player = localPlayer()
    return player and player.Character or nil
end

local function characterParts()
    local char = character()
    if not char then
        return nil, nil, nil
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
    return char, root, hum
end

local function applyWalk()
    local _, _, hum = characterParts()
    if hum then
        pcall(function()
            hum.WalkSpeed = state.walkSpeed
        end)
    end
end

local function applyJump()
    local _, _, hum = characterParts()
    if hum then
        pcall(function()
            hum.UseJumpPower = true
            hum.JumpPower = state.jumpPower
        end)
    end
end

local function bindCharacter()
    local player = localPlayer()
    if not player or state.charConn then
        return
    end
    state.charConn = player.CharacterAdded:Connect(function()
        sched.spawn(function()
            sched.wait(0.6)
            if state.touchedWalk then
                applyWalk()
            end
            if state.touchedJump then
                applyJump()
            end
            if state.fly then
                M.setFly(true)
            end
        end)
    end)
end

local function ensureInput()
    local UIS = refs.UserInputService
    if not UIS or state.inputConn then
        return
    end
    state.inputConn = UIS.JumpRequest:Connect(function()
        if not state.infiniteJump then
            return
        end
        local _, _, hum = characterParts()
        if hum then
            pcall(function()
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end)
        end
    end)
end

local function ensureStep()
    local RunService = refs.RunService
    if not RunService or state.stepConn then
        return
    end
    state.stepConn = RunService.Stepped:Connect(function()
        if not state.noclip then
            return
        end
        local char = character()
        if not char then
            return
        end
        local list = char:GetDescendants()
        for i = 1, #list do
            local part = list[i]
            local isPart = false
            pcall(function()
                isPart = part:IsA("BasePart") and part.Name ~= "HumanoidRootPart"
            end)
            if isPart then
                if state.noclipSaved[part] == nil then
                    state.noclipSaved[part] = part.CanCollide
                end
                pcall(function()
                    part.CanCollide = false
                end)
            end
        end
    end)
end

local function detachFly()
    if state.flyConn then
        pcall(function()
            state.flyConn:Disconnect()
        end)
        state.flyConn = nil
    end
    if state.flyBody then
        pcall(function()
            state.flyBody:Destroy()
        end)
        state.flyBody = nil
    end
    if state.flyHum then
        pcall(function()
            state.flyHum.PlatformStand = false
        end)
        state.flyHum = nil
    end
end

local function updateFly()
    local body = state.flyBody
    if not body or not body.Parent then
        detachFly()
        return
    end
    local UIS = refs.UserInputService
    local camera = refs.Workspace and refs.Workspace.CurrentCamera
    local move = Vector3.new(0, 0, 0)
    if UIS and camera then
        local look = camera.CFrame.LookVector
        local right = camera.CFrame.RightVector
        if UIS:IsKeyDown(Enum.KeyCode.W) then
            move = move + look
        end
        if UIS:IsKeyDown(Enum.KeyCode.S) then
            move = move - look
        end
        if UIS:IsKeyDown(Enum.KeyCode.D) then
            move = move + right
        end
        if UIS:IsKeyDown(Enum.KeyCode.A) then
            move = move - right
        end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then
            move = move + Vector3.new(0, 1, 0)
        end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.LeftShift) then
            move = move - Vector3.new(0, 1, 0)
        end
    end
    if move.Magnitude > 0 then
        move = move.Unit
    end
    body.Velocity = move * state.flySpeed
end

local function attachFly()
    detachFly()
    local _, root, hum = characterParts()
    if not root then
        return false, "character not loaded"
    end
    local RunService = refs.RunService
    local body = Instance.new("BodyVelocity")
    body.Name = "server-dumb-fly"
    body.MaxForce = Vector3.new(100000, 100000, 100000)
    body.Velocity = Vector3.new(0, 0, 0)
    body.Parent = root
    state.flyBody = body
    state.flyHum = hum
    if hum then
        pcall(function()
            hum.PlatformStand = true
        end)
    end
    if RunService then
        state.flyConn = RunService.RenderStepped:Connect(updateFly)
    end
    return true
end

function M.setup()
    bindCharacter()
    ensureInput()
    ensureStep()
    return true
end

function M.setWalkSpeed(value)
    value = math.max(1, math.min(500, tonumber(value) or 16))
    state.walkSpeed = value
    state.touchedWalk = true
    M.setup()
    applyWalk()
    return value
end

function M.setJumpPower(value)
    value = math.max(1, math.min(1000, tonumber(value) or 50))
    state.jumpPower = value
    state.touchedJump = true
    M.setup()
    applyJump()
    return value
end

function M.setFlySpeed(value)
    state.flySpeed = math.max(5, math.min(500, tonumber(value) or 60))
    return state.flySpeed
end

function M.setInfiniteJump(on)
    state.infiniteJump = on == true
    M.setup()
    return state.infiniteJump
end

function M.setFly(on)
    if on then
        M.setup()
        local ok, err = attachFly()
        state.fly = ok == true
        if not ok then
            log.warn("fly: " .. tostring(err))
        end
        return state.fly, err
    end
    state.fly = false
    detachFly()
    return true
end

function M.setNoclip(on)
    if not on then
        for part, value in pairs(state.noclipSaved) do
            pcall(function()
                if part.Parent then
                    part.CanCollide = value
                end
            end)
        end
        state.noclipSaved = {}
    end
    state.noclip = on == true
    M.setup()
    return state.noclip
end

function M.setFullbright(on)
    local Lighting = refs.Lighting
    if not Lighting then
        return false, "no Lighting"
    end
    if on then
        if not state.lightingSaved then
            state.lightingSaved = {
                Brightness = Lighting.Brightness,
                ClockTime = Lighting.ClockTime,
                FogEnd = Lighting.FogEnd,
                GlobalShadows = Lighting.GlobalShadows,
                Ambient = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
            }
        end
        pcall(function()
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.FogEnd = 1000000
            Lighting.GlobalShadows = false
            Lighting.Ambient = Color3.fromRGB(190, 190, 190)
            Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190)
        end)
        state.fullbright = true
    else
        local saved = state.lightingSaved
        if saved then
            pcall(function()
                Lighting.Brightness = saved.Brightness
                Lighting.ClockTime = saved.ClockTime
                Lighting.FogEnd = saved.FogEnd
                Lighting.GlobalShadows = saved.GlobalShadows
                Lighting.Ambient = saved.Ambient
                Lighting.OutdoorAmbient = saved.OutdoorAmbient
            end)
            state.lightingSaved = nil
        end
        state.fullbright = false
    end
    return state.fullbright
end

function M.setAntiAfk(on)
    state.antiAfk = on == true
    if state.antiAfk and not state.antiAfkRunning then
        state.antiAfkRunning = true
        sched.spawn(function()
            while state.antiAfk do
                local VirtualUser = refs.VirtualUser
                if VirtualUser then
                    pcall(function()
                        VirtualUser:CaptureController()
                        VirtualUser:ClickButton1(Vector2.new(0, 0))
                    end)
                end
                sched.wait(60)
            end
            state.antiAfkRunning = false
        end)
    end
    return state.antiAfk
end

function M.resetCharacter()
    local char = character()
    if not char then
        return false, "character not loaded"
    end
    local ok = pcall(function()
        char:BreakJoints()
    end)
    if not ok then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            pcall(function()
                hum.Health = 0
            end)
        end
    end
    return true
end

function M.snapshot()
    local _, root, hum = characterParts()
    return {
        walkSpeed = state.walkSpeed,
        jumpPower = state.jumpPower,
        flySpeed = state.flySpeed,
        infiniteJump = state.infiniteJump,
        fly = state.fly,
        noclip = state.noclip,
        fullbright = state.fullbright,
        antiAfk = state.antiAfk,
        currentWalkSpeed = hum and hum.WalkSpeed or state.walkSpeed,
        currentJumpPower = hum and hum.JumpPower or state.jumpPower,
        position = root and root.Position or nil,
    }
end

return M

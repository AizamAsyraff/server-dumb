-- Behavior probes. Opt-in only: these move the local character and can trip
-- a server-side anti-cheat. Every change is restored before returning.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local util = __require("core.util")

local function waitForCharacter(timeout)
    local Players = refs.Players
    if not Players then
        return nil
    end
    local player = Players.LocalPlayer
    if not player then
        return nil
    end
    local deadline = os.clock() + (timeout or 5)
    while os.clock() < deadline do
        local char = player.Character
        if char and char:FindFirstChildOfClass("Humanoid") then
            return char
        end
        env.wait(0.1)
    end
    return player.Character
end

local function readNumber(inst, prop, fallback)
    local value = util.safeGet(inst, prop, fallback)
    if type(value) == "number" then
        return value
    end
    return fallback
end

function M.run(cfg)
    local results = {
        tests = {},
        notes = {},
        started_at = util.isoNow(),
    }
    local char = waitForCharacter(5)
    if not char then
        results.error = "local character not found"
        return results
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then
        results.error = "local humanoid not found"
        return results
    end

    local baseSpeed = readNumber(hum, "WalkSpeed", 16)
    hum.WalkSpeed = baseSpeed + 40
    env.wait(1.2)
    local readSpeed = readNumber(hum, "WalkSpeed", baseSpeed)
    hum.WalkSpeed = baseSpeed
    results.tests.speed = {
        base = baseSpeed,
        set = baseSpeed + 40,
        read = readSpeed,
        snapped = math.abs(readSpeed - baseSpeed) < 0.01,
    }

    local okJump = pcall(function()
        local basePower = readNumber(hum, "JumpPower", 50)
        hum.JumpPower = basePower + 50
        env.wait(0.8)
        local readPower = readNumber(hum, "JumpPower", basePower)
        hum.JumpPower = basePower
        results.tests.jump = {
            base = basePower,
            set = basePower + 50,
            read = readPower,
            snapped = math.abs(readPower - basePower) < 0.01,
        }
    end)
    if not okJump then
        results.notes[#results.notes + 1] = "jump probe skipped"
    end

    local root = nil
    pcall(function()
        root = char:FindFirstChild("HumanoidRootPart")
    end)
    if root then
        local origin = nil
        pcall(function()
            origin = root.CFrame
        end)
        if origin then
            local teleports = {}
            local distances = { 5, 20, 60 }
            for i = 1, #distances do
                local distance = distances[i]
                local target = origin + Vector3.new(distance, 0, 0)
                pcall(function()
                    root.CFrame = target
                end)
                env.wait(0.6)
                local current = nil
                pcall(function()
                    current = root.Position
                end)
                local offset = 999
                if current then
                    offset = util.round((current - target.Position).Magnitude, 2)
                end
                teleports[#teleports + 1] = {
                    distance = distance,
                    offset = offset,
                    held = offset < 1.0,
                }
                pcall(function()
                    root.CFrame = origin
                end)
                env.wait(0.3)
            end
            results.tests.teleport = teleports
        end
    else
        results.notes[#results.notes + 1] = "no HumanoidRootPart; teleport probe skipped"
    end

    results.finished_at = util.isoNow()
    return results
end

return M

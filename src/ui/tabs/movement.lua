-- Movement tab: speed, jump, fly, noclip, fullbright.
local M = {}

local log = __require("core.log")
local movement = __require("features.movement")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    movement.setup()
    local snap = movement.snapshot()

    local status = widgets.label(parent, "", 34, {
        font = fonts.code,
        size = 11,
        color = colors.muted,
        valign = Enum.TextYAlignment.Top,
    })

    widgets.section(parent, "Speed")
    widgets.slider(parent, "WalkSpeed", 8, 300, snap.walkSpeed, 1, function(value)
        movement.setWalkSpeed(value)
    end)
    widgets.slider(parent, "JumpPower", 20, 500, snap.jumpPower, 1, function(value)
        movement.setJumpPower(value)
    end)
    widgets.slider(parent, "FlySpeed", 10, 300, snap.flySpeed, 1, function(value)
        movement.setFlySpeed(value)
    end)

    widgets.section(parent, "Toggles")
    widgets.toggle(parent, "Infinite jump", snap.infiniteJump, function(value)
        movement.setInfiniteJump(value)
    end)
    local flyToggle
    flyToggle = widgets.toggle(parent, "Fly (WASD + Space/Ctrl)", snap.fly, function(value)
        local ok, err = movement.setFly(value)
        if not ok then
            log.warn("fly: " .. tostring(err))
            if flyToggle then
                flyToggle.set(false, true)
            end
        end
    end)
    widgets.toggle(parent, "Noclip", snap.noclip, function(value)
        movement.setNoclip(value)
    end)
    widgets.toggle(parent, "Fullbright", snap.fullbright, function(value)
        local ok, err = movement.setFullbright(value)
        if not ok then
            log.warn("fullbright: " .. tostring(err))
        end
    end)
    widgets.toggle(parent, "Anti-AFK", snap.antiAfk, function(value)
        movement.setAntiAfk(value)
    end)

    widgets.button(parent, "Reset character", 30, colors.button, function()
        local ok, err = movement.resetCharacter()
        if not ok then
            log.warn("reset: " .. tostring(err))
        end
    end)

    widgets.note(parent, "Fly: W/A/S/D to move, Space to rise, LeftShift or LeftCtrl to sink. Values reapply after respawn.", 34)

    local function refresh()
        local now = movement.snapshot()
        local pos = now.position
        status.Text = string.format(
            "current: ws %s | jump %s | fly %s\nposition: %s",
            tostring(math.floor((now.currentWalkSpeed or 0) + 0.5)),
            tostring(math.floor((now.currentJumpPower or 0) + 0.5)),
            now.fly and "ON" or "off",
            pos and string.format("%.0f, %.0f, %.0f", pos.X, pos.Y, pos.Z) or "no character"
        )
    end

    refresh()
    return refresh
end

return M

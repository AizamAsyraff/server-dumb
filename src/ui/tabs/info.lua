-- Info tab: identity, output path, copy helpers, rejoin and unload.
local M = {}

local config = __require("config")
local env = __require("core.env")
local log = __require("core.log")
local capture = __require("capture.session")
local refs = __require("services.refs")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

local function copy(value, label)
    local text = tostring(value or "")
    if env.setclipboard then
        local ok = pcall(env.setclipboard, text)
        if ok then
            log.info("menu: " .. label .. " copied")
            return
        end
    end
    log.info("menu: " .. label .. " -> " .. text)
end

function M.build(parent, ctx)
    local cfg = ctx.cfg or {}
    local info = widgets.label(parent, "", 150, {
        font = fonts.code,
        size = 11,
        color = colors.text,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    local row1 = widgets.row(parent, 28)
    widgets.smallButton(row1, "Copy PlaceId", UDim2.new(0, 0, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.button, function()
        copy(game.PlaceId, "PlaceId")
    end)
    widgets.smallButton(row1, "Copy JobId", UDim2.new(0.5, 3, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.button, function()
        copy(game.JobId, "JobId")
    end)

    local row2 = widgets.row(parent, 28)
    widgets.smallButton(row2, "Copy dump path", UDim2.new(0, 0, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.button, function()
        local stats = capture.stats()
        copy(stats.exported or stats.root or "", "dump path")
    end)
    widgets.smallButton(row2, "Rejoin server", UDim2.new(0.5, 3, 0, 1), UDim2.new(0.5, -3, 0, 26), colors.accent2, function()
        local TeleportService = refs.TeleportService
        local Players = refs.Players
        local player = Players and Players.LocalPlayer
        if not TeleportService or not player then
            log.warn("rejoin: TeleportService unavailable")
            return
        end
        local ok, err = pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
        end)
        if not ok then
            log.warn("rejoin: " .. tostring(err))
        end
    end)

    widgets.button(parent, "Unload menu (capture keeps its files)", 30, colors.danger, function()
        if ctx.menu and ctx.menu.destroy then
            ctx.menu.destroy()
        end
    end)

    widgets.note(parent, "The menu can be hidden with " .. tostring(cfg.menu_key or "RightShift") .. " and reopened from the small SD button.", 28)
    widgets.note(parent, "Only replicated client data is readable. ServerScriptService and ServerStorage never reach this client.", 30)

    local function refresh()
        local stats = capture.stats()
        local Players = refs.Players
        local count = 0
        if Players then
            local ok, list = pcall(function()
                return Players:GetPlayers()
            end)
            if ok and type(list) == "table" then
                count = #list
            end
        end
        local streaming = false
        pcall(function()
            streaming = workspace.StreamingEnabled == true
        end)
        info.Text = string.format(
            "version   %s\nplace     %s\ngame      %s\njob       %s\nexecutor  %s\nstreaming %s | players %d\ncapture   %s\nroot      %s",
            tostring(config.version),
            tostring(game.PlaceId),
            tostring(game.GameId),
            tostring(game.JobId),
            tostring(env.executorName),
            streaming and "on" or "off",
            count,
            stats.active and "running" or "idle",
            tostring(stats.exported or stats.root or "none")
        )
    end

    refresh()
    return refresh
end

return M

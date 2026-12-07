-- Capture tab: the main flow. Start, play, stop and save.
local M = {}

local env = __require("core.env")
local log = __require("core.log")
local capture = __require("capture.session")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    local cfg = ctx.cfg or {}

    local status = widgets.label(parent, "", 60, {
        font = fonts.code,
        size = 11,
        valign = Enum.TextYAlignment.Top,
    })

    local start = widgets.button(parent, "Start capture", 34, colors.accent, function()
        if capture.isActive() then
            log.info("menu: capture already running")
            return
        end
        local ok, root = pcall(capture.start, cfg)
        if ok then
            log.info("menu: capture on -> " .. tostring(root))
        else
            log.error("menu: capture failed: " .. tostring(root))
        end
    end)

    local stop = widgets.button(parent, "Stop & save", 34, colors.danger, function()
        if not capture.isActive() then
            log.info("menu: no active capture")
            return
        end
        local ok, root = pcall(capture.stop, cfg)
        if ok and root then
            log.info("menu: saved -> " .. tostring(root))
        elseif not ok then
            log.error("menu: save failed: " .. tostring(root))
        end
    end)

    widgets.button(parent, "Force export snapshot", 30, colors.button, function()
        local ok, root = pcall(capture.export, cfg)
        if ok then
            log.info("menu: exported -> " .. tostring(root))
        else
            log.error("menu: export failed: " .. tostring(root))
        end
    end)

    widgets.button(parent, "Copy output path", 30, colors.button, function()
        local stats = capture.stats()
        local path = stats.exported or stats.root
        if not path then
            log.warn("menu: no path yet")
            return
        end
        if env.setclipboard then
            local ok = pcall(env.setclipboard, path)
            if ok then
                log.info("menu: path copied")
                return
            end
        end
        log.info("menu: path -> " .. tostring(path))
    end)

    local pathLabel = widgets.label(parent, "no capture yet", 34, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    widgets.section(parent, "Options")
    widgets.toggle(parent, "Remote spy while capturing", cfg.capture_spy ~= false, function(value)
        cfg.capture_spy = value
    end)
    widgets.toggle(parent, "Export files when stopped", cfg.export_on_stop ~= false, function(value)
        cfg.export_on_stop = value
    end)

    widgets.note(parent, "Start before you move. Streaming maps only send parts near the player, so climb the full route before stopping.", 34)

    if ctx.hooks and ctx.hooks.runDump then
        widgets.section(parent, "One-pass dump")
        widgets.button(parent, "Full dump now (slow)", 30, colors.button, function()
            local ok, err = pcall(ctx.hooks.runDump)
            if not ok then
                log.error("menu: dump failed: " .. tostring(err))
            end
        end)
        widgets.note(parent, "Walk the whole replicated tree once. Capture is better for streaming maps.", 24)
    end

    local function refresh()
        local stats = capture.stats()
        status.Text = string.format(
            "parts      %d\ncheckpoints %d\nplayers    %d\nremotes    %d\nscans %d   spy %s%s",
            stats.parts,
            stats.checkpoints,
            stats.players,
            stats.remotes,
            stats.scans,
            stats.spy and "ON" or "off",
            stats.truncated and "   TRUNCATED" or ""
        )
        if stats.active then
            start.Text = "Capture running..."
            start.BackgroundColor3 = colors.panel2
        else
            start.Text = "Start capture"
            start.BackgroundColor3 = colors.accent
        end
        stop.Active = stats.active
        local path = stats.exported or stats.root
        if path then
            pathLabel.Text = (stats.exported and "saved: " or "live: ") .. path
            pathLabel.TextColor3 = stats.exported and colors.accent or colors.muted
        else
            pathLabel.Text = "no capture yet"
            pathLabel.TextColor3 = colors.muted
        end
    end

    refresh()
    return refresh
end

return M

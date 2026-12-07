-- Teleport tab: checkpoint list built from the live map and saved captures.
local M = {}

local env = __require("core.env")
local log = __require("core.log")
local teleport = __require("features.teleport")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    local filter = ""

    local status = widgets.label(parent, "scanning...", 32, {
        size = 11,
        color = colors.muted,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    local quick = widgets.row(parent, 30)
    widgets.smallButton(quick, "Basecamp", UDim2.new(0, 0, 0, 2), UDim2.new(0.25, -3, 0, 26), colors.button, function()
        local ok, err = teleport.teleportToName("BaseCamp")
        if not ok then
            log.warn("teleport: " .. tostring(err))
        end
    end)
    widgets.smallButton(quick, "Highest", UDim2.new(0.25, 3, 0, 2), UDim2.new(0.25, -6, 0, 26), colors.accent2, function()
        local record = teleport.highest()
        if not record then
            log.warn("teleport: no targets")
            return
        end
        local ok, err = teleport.teleportTo(record)
        if not ok then
            log.warn("teleport: " .. tostring(err))
        end
    end)
    widgets.smallButton(quick, "Aim", UDim2.new(0.5, 3, 0, 2), UDim2.new(0.25, -6, 0, 26), colors.button, function()
        local ok, err = teleport.teleportToAim(800)
        if not ok then
            log.warn("teleport: " .. tostring(err))
        end
    end)
    widgets.smallButton(quick, "Refresh", UDim2.new(0.75, 3, 0, 2), UDim2.new(0.25, -3, 0, 26), colors.button, function()
        teleport.refresh()
    end)

    widgets.textbox(parent, "filter by name or path, press Enter", "", function(text)
        filter = string.lower(text or "")
    end)

    local listFrame = widgets.listFrame(parent, 4)
    local lastKey = nil

    local function matches(record)
        if filter == "" then
            return true
        end
        local name = string.lower(record.name or "")
        local path = string.lower(record.path or "")
        return string.find(name, filter, 1, true) ~= nil or string.find(path, filter, 1, true) ~= nil
    end

    local function rebuild(force)
        local records = teleport.list(force)
        local visible = {}
        for i = 1, #records do
            if matches(records[i]) then
                visible[#visible + 1] = records[i]
            end
        end

        local parts = {}
        for i = 1, #visible do
            parts[#parts + 1] = visible[i].name .. "|" .. tostring(visible[i].source)
        end
        local key = table.concat(parts, ";")
        if key == lastKey then
            return
        end
        lastKey = key

        widgets.clear(listFrame)
        for i = 1, #visible do
            local record = visible[i]
            local label = string.format("%s   [%s]", record.name, tostring(record.source))
            local color = colors.panel
            local lower = string.lower(record.name)
            if lower == "basecamp" then
                color = colors.panel2
            elseif record.order >= 10000 then
                color = colors.accent2
            end
            widgets.listButton(listFrame, label, 30, color, function()
                local ok, err = teleport.teleportTo(record)
                if ok then
                    status.Text = "teleported to " .. tostring(record.name)
                    status.TextColor3 = colors.accent
                else
                    status.Text = "teleport failed: " .. tostring(err)
                    status.TextColor3 = colors.warning
                end
            end)
        end

        local liveCount, savedCount = 0, 0
        for i = 1, #records do
            if records[i].source == "saved" then
                savedCount = savedCount + 1
            else
                liveCount = liveCount + 1
            end
        end
        status.Text = string.format(
            "%d targets (%d live, %d saved). Peak and Summit parts are included.",
            #records,
            liveCount,
            savedCount
        )
        status.TextColor3 = colors.muted
    end

    widgets.button(parent, "Copy checkpoint list", 28, colors.button, function()
        local text = teleport.asText()
        if env.setclipboard then
            local ok = pcall(env.setclipboard, text)
            if ok then
                log.info("teleport: list copied")
                return
            end
        end
        log.info("teleport list:\n" .. text)
    end)

    widgets.note(parent, "Tip: click a row to move. The Aim button teleports to whatever the camera is pointing at.", 28)

    rebuild(true)
    return function()
        rebuild(false)
    end
end

return M

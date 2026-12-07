-- Players tab: distance, teleport and spectate.
local M = {}

local log = __require("core.log")
local playerTools = __require("features.player_tools")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

function M.build(parent, ctx)
    local status = widgets.label(parent, "", 28, {
        size = 11,
        color = colors.muted,
    })

    local top = widgets.row(parent, 28)
    widgets.smallButton(top, "Unspectate", UDim2.new(0, 0, 0, 1), UDim2.new(1, 0, 0, 26), colors.button, function()
        playerTools.unspectate()
    end)

    local listFrame = widgets.listFrame(parent, 4)
    local rows = {}
    local lastNameKey = nil

    local function playerLine(record)
        local bits = {
            record.display_name or record.name,
            "(@" .. tostring(record.name) .. ")",
        }
        if record.is_local then
            bits[#bits + 1] = "YOU"
        end
        if record.distance then
            bits[#bits + 1] = tostring(record.distance) .. "m"
        end
        if record.health then
            bits[#bits + 1] = "HP " .. tostring(record.health)
        end
        return table.concat(bits, "  ")
    end

    local function rebuild(records)
        local parts = {}
        for i = 1, #records do
            parts[#parts + 1] = records[i].name
        end
        local key = table.concat(parts, ",")
        if key == lastNameKey then
            return
        end
        lastNameKey = key
        widgets.clear(listFrame)
        rows = {}

        for i = 1, #records do
            local record = records[i]
            local row = widgets.row(listFrame, 34)
            local label = widgets.label(row, "", 34, {
                size = 11,
                color = record.is_local and colors.accent or colors.text,
            })
            label.Size = UDim2.new(1, -140, 1, 0)

            local watch = widgets.smallButton(row, "Watch", UDim2.new(1, -138, 0, 4), UDim2.new(0, 66, 0, 26), colors.button, function()
                if playerTools.spectating() == record.name then
                    playerTools.unspectate()
                else
                    local ok, err = playerTools.spectate(record.name)
                    if not ok then
                        log.warn("spectate: " .. tostring(err))
                    end
                end
            end)

            widgets.smallButton(row, "TP", UDim2.new(1, -68, 0, 4), UDim2.new(0, 64, 0, 26), colors.accent2, function()
                local ok, err = playerTools.teleportTo(record.name)
                if not ok then
                    log.warn("player tp: " .. tostring(err))
                end
            end)

            rows[record.name] = {
                label = label,
                watch = watch,
                record = record,
            }
        end
    end

    local function refresh()
        local records = playerTools.list()
        rebuild(records)
        for i = 1, #records do
            local record = records[i]
            local row = rows[record.name]
            if row then
                row.label.Text = playerLine(record)
                row.watch.Text = playerTools.spectating() == record.name and "Stop" or "Watch"
            end
        end
        local spectating = playerTools.spectating()
        status.Text = string.format(
            "%d players%s",
            #records,
            spectating and ("  |  watching " .. tostring(spectating)) or ""
        )
    end

    refresh()
    return refresh
end

return M

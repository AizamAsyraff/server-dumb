-- Remotes tab: registry, live spy feed, and a small client-side caller.
local M = {}

local json = __require("core.json")
local log = __require("core.log")
local remoteTools = __require("features.remote_tools")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

local function shortPath(path)
    local text = tostring(path or "")
    text = text:gsub("^ReplicatedStorage%.", "")
    text = text:gsub("^ReplicatedFirst%.", "")
    return text
end

local function resultText(value)
    if value == nil then
        return "ok (no return value)"
    end
    if type(value) == "table" then
        local ok, text = pcall(json.encode, value, false)
        if ok then
            if #text > 400 then
                return "ok: " .. text:sub(1, 397) .. "..."
            end
            return "ok: " .. text
        end
    end
    local text = tostring(value)
    if #text > 400 then
        text = text:sub(1, 397) .. "..."
    end
    return "ok: " .. text
end

function M.build(parent, ctx)
    local filter = ""
    local selectedPath = nil
    local selectedClass = nil
    local lastKey = nil

    local status = widgets.label(parent, "", 26, {
        size = 11,
        color = colors.muted,
    })

    local spyToggle
    spyToggle = widgets.toggle(parent, "Remote spy", remoteTools.spyActive(), function(value)
        if value then
            local ok, err = remoteTools.startSpy()
            if not ok then
                log.warn("spy: " .. tostring(err))
                spyToggle.set(false, true)
            end
        else
            remoteTools.stopSpy()
        end
    end)

    local feed = widgets.label(parent, "spy off", 150, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
        valign = Enum.TextYAlignment.Top,
    })

    widgets.button(parent, "Clear feed", 26, colors.button, function()
        remoteTools.clearRecent()
    end)

    widgets.section(parent, "Registry")
    widgets.textbox(parent, "filter remotes, press Enter", "", function(text)
        filter = string.lower(text or "")
    end)

    widgets.button(parent, "Refresh registry", 26, colors.button, function()
        remoteTools.refresh()
    end)

    local listFrame = widgets.listFrame(parent, 3)

    widgets.section(parent, "Selected remote")
    local selectedLabel = widgets.label(parent, "none - click a row above", 34, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
    })
    widgets.button(parent, "Copy selected path", 26, colors.button, function()
        if not selectedPath then
            log.warn("remote: nothing selected")
            return
        end
        local ok, err = remoteTools.copy(selectedPath)
        if not ok then
            log.warn("clipboard: " .. tostring(err))
        end
    end)

    widgets.note(parent, "Arguments are a JSON array, for example [] or [1, \"text\"]. Method follows the remote class. Calls run from your client and may be rejected by the server.", 40)
    local argsBox = widgets.textbox(parent, "[]", "[]", nil)
    local callButton = widgets.button(parent, "Call selected remote", 30, colors.accent2, function() end)
    local resultLabel = widgets.label(parent, "", 36, {
        font = fonts.code,
        size = 10,
        color = colors.muted,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })

    callButton.MouseButton1Click:Connect(function()
        if not selectedPath then
            log.warn("remote: nothing selected")
            return
        end
        local ok, result = remoteTools.call(selectedPath, argsBox.Text)
        if ok then
            log.info("remote: " .. tostring(selectedPath) .. " -> " .. tostring(result))
        else
            log.warn("remote: " .. tostring(result))
        end
        resultLabel.Text = ok and resultText(result) or ("error: " .. tostring(result))
        resultLabel.TextColor3 = ok and colors.accent or colors.warning
    end)

    local function rebuild(force)
        local list = remoteTools.list(force)
        local visible = {}
        for i = 1, #list do
            local remote = list[i]
            if filter == "" then
                visible[#visible + 1] = remote
            else
                local name = string.lower(remote.name or "")
                local path = string.lower(remote.path or "")
                if string.find(name, filter, 1, true) or string.find(path, filter, 1, true) then
                    visible[#visible + 1] = remote
                end
            end
        end

        local key = tostring(#list) .. "|" .. tostring(#visible) .. "|" .. filter .. "|" .. tostring(selectedPath)
        if key == lastKey then
            return
        end
        lastKey = key
        widgets.clear(listFrame)

        for i = 1, #visible do
            local remote = visible[i]
            local kind = remote.class == "RemoteFunction" and "RF" or "RE"
            local isSelected = remote.path == selectedPath
            local button = widgets.listButton(
                listFrame,
                string.format("%s  %s   %s", kind, tostring(remote.name), shortPath(remote.path)),
                24,
                isSelected and colors.accent2 or colors.panel,
                function()
                    selectedPath = remote.path
                    selectedClass = remote.class
                    selectedLabel.Text = string.format("%s\n%s", tostring(remote.name), tostring(remote.path))
                    selectedLabel.TextColor3 = colors.text
                    remoteTools.copy(remote.path)
                    lastKey = nil
                    rebuild(false)
                end
            )
            button.TextSize = 10
        end

        status.Text = string.format(
            "%d remotes | %d shown%s",
            #list,
            #visible,
            selectedClass and (" | selected: " .. tostring(selectedClass)) or ""
        )
    end

    local function refreshFeed()
        local active = remoteTools.spyActive()
        spyToggle.set(active, true)
        if not active then
            feed.Text = "spy off\nStart a capture or turn Remote spy on.\n\nCalls will appear here, newest first."
            feed.TextColor3 = colors.muted
            return
        end
        local list = remoteTools.recent(10)
        local lines = {}
        for i = 1, #list do
            lines[#lines + 1] = remoteTools.describe(list[i])
        end
        if #lines == 0 then
            feed.Text = "spy on, waiting for calls..."
        else
            feed.Text = table.concat(lines, "\n")
        end
        feed.TextColor3 = colors.text
    end

    local function refresh()
        rebuild(false)
        refreshFeed()
    end

    rebuild(true)
    refreshFeed()
    return refresh
end

return M

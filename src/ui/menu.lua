-- Full in-game menu: capture, teleport, movement, players, remotes and info.
-- The window is built once and can be hidden with the configured key or the
-- small floating button. Capture keeps running while the menu is hidden.
local M = {}

local config = __require("config")
local env = __require("core.env")
local log = __require("core.log")
local sched = __require("core.sched")
local capture = __require("capture.session")
local teleport = __require("features.teleport")
local movement = __require("features.movement")
local refs = __require("services.refs")
local widgets = __require("ui.widgets")
local theme = __require("ui.theme")
local captureTab = __require("ui.tabs.capture")
local teleportTab = __require("ui.tabs.teleport")
local movementTab = __require("ui.tabs.movement")
local playersTab = __require("ui.tabs.players")
local remotesTab = __require("ui.tabs.remotes")
local infoTab = __require("ui.tabs.info")

local colors = theme.colors
local fonts = theme.fonts

local TABS = {
    { key = "capture", label = "Capture", build = captureTab.build },
    { key = "teleport", label = "Teleport", build = teleportTab.build },
    { key = "movement", label = "Movement", build = movementTab.build },
    { key = "players", label = "Players", build = playersTab.build },
    { key = "remotes", label = "Remotes", build = remotesTab.build },
    { key = "info", label = "Info", build = infoTab.build },
}

local state = {
    gui = nil,
    window = nil,
    content = nil,
    status = nil,
    pill = nil,
    tabs = {},
    buttons = {},
    active = 1,
    cfg = nil,
    hooks = nil,
    keyConn = nil,
    refreshLoop = false,
}

local function targetGui()
    local Players = refs.Players
    local player = Players and Players.LocalPlayer
    if player then
        local ok, gui = pcall(function()
            return player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui", 5)
        end)
        if ok and gui then
            return gui
        end
    end
    local ok, core = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and core then
        return core
    end
    return nil
end

local function viewportSize()
    local Workspace = refs.Workspace
    local camera = Workspace and Workspace.CurrentCamera
    local size = camera and camera.ViewportSize
    if size and size.X and size.Y and size.X > 0 and size.Y > 0 then
        return size
    end
    return { X = 1280, Y = 720 }
end

local function updateStatus()
    if not state.status then
        return
    end
    local stats = capture.stats()
    local tab = TABS[state.active]
    local key = tostring((state.cfg and state.cfg.menu_key) or "RightShift")
    state.status.Text = string.format(
        "%s toggle  |  %s  |  %s  |  parts %d  cp %d",
        key,
        tab and tab.label or "?",
        stats.active and "capturing" or "idle",
        stats.parts,
        stats.checkpoints
    )
    state.status.TextColor3 = stats.active and colors.accent or colors.muted
end

local function selectTab(index)
    if not state.tabs[index] then
        return
    end
    state.active = index
    for i = 1, #state.tabs do
        local tab = state.tabs[i]
        if tab.panel then
            tab.panel.Visible = i == index
        end
        if tab.button then
            tab.button.setActive(i == index)
        end
    end
    local tab = state.tabs[index]
    if tab and tab.refresh then
        local ok, err = pcall(tab.refresh)
        if not ok then
            log.warn("menu: " .. tostring(tab.def.key) .. " refresh: " .. tostring(err))
        end
    end
    updateStatus()
end

local function buildTabBar(parent, width)
    local bar = widgets.new("Frame", {
        Size = UDim2.new(1, 0, 0, 56),
        Position = UDim2.new(0, 0, 0, 38),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)

    local columnWidth = math.floor((width - 32) / 3)
    local rows = {
        { 2, 1 },
        { 30, 4 },
    }
    for rowIndex = 1, #rows do
        local y = rows[rowIndex][1]
        local first = rows[rowIndex][2]
        local row = widgets.new("Frame", {
            Size = UDim2.new(1, 0, 0, 24),
            Position = UDim2.new(0, 12, 0, y),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
        }, bar)
        for column = 0, 2 do
            local tabIndex = first + column
            local def = TABS[tabIndex]
            if def then
                local button = widgets.tabButton(row, def.label, column * (columnWidth + 4), columnWidth, function()
                    selectTab(tabIndex)
                end)
                state.buttons[tabIndex] = button
            end
        end
    end
    return bar
end

local function makeDraggable(header, window)
    local dragging = false
    local dragStart = nil
    local startPosition = nil

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = window.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)

    header.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            window.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end)
end

local function buildWindow(parent, cfg, hooks)
    local viewport = viewportSize()
    local width = math.max(320, math.min(580, (viewport.X or 1280) - 32))
    local height = math.max(280, math.min(440, (viewport.Y or 720) - 80))

    pcall(function()
        local old = parent:FindFirstChild("server-dumb-menu")
        if old then
            old:Destroy()
        end
    end)

    local gui = widgets.new("ScreenGui", {
        Name = "server-dumb-menu",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 9999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, parent)

    local window = widgets.new("Frame", {
        Name = "Main",
        Size = UDim2.fromOffset(width, height),
        Position = UDim2.new(0.5, -math.floor(width / 2), 0.5, -math.floor(height / 2)),
        BackgroundColor3 = colors.bg,
        BorderSizePixel = 0,
        ClipsDescendants = false,
    }, gui)
    widgets.corner(window, 10)
    widgets.stroke(window, colors.line, 1)

    local header = widgets.new("Frame", {
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = colors.panel,
        BorderSizePixel = 0,
        Active = true,
    }, window)
    widgets.corner(header, 10)

    widgets.label(header, "server-dumb  v" .. tostring(config.version), 34, {
        size = 13,
        font = fonts.bold,
    }).Size = UDim2.new(1, -80, 1, 0)
    local title = widgets.label(header, "capture + tools", 34, {
        size = 10,
        color = colors.muted,
        align = Enum.TextXAlignment.Right,
    })
    title.Size = UDim2.new(0, 120, 1, 0)
    title.Position = UDim2.new(1, -162, 0, 0)

    widgets.smallButton(header, "-", UDim2.new(1, -32, 0, 4), UDim2.new(0, 26, 0, 26), colors.button, function()
        M.hide()
    end)

    buildTabBar(window, width)

    local content = widgets.new("Frame", {
        Size = UDim2.new(1, 0, 1, -120),
        Position = UDim2.new(0, 0, 0, 98),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, window)

    local status = widgets.new("TextLabel", {
        Size = UDim2.new(1, -16, 0, 14),
        Position = UDim2.new(0, 8, 1, -20),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = colors.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Font = fonts.code,
        TextSize = 10,
    }, window)

    local pill = widgets.new("TextButton", {
        Name = "server-dumb-pill",
        Size = UDim2.fromOffset(44, 44),
        Position = UDim2.new(1, -64, 0, 20),
        BackgroundColor3 = colors.accent,
        BorderSizePixel = 0,
        Text = "SD",
        TextColor3 = colors.bg,
        Font = fonts.bold,
        TextSize = 14,
        Visible = false,
        AutoButtonColor = true,
    }, gui)
    widgets.corner(pill, 10)
    widgets.stroke(pill, colors.line, 1)

    makeDraggable(header, window)

    state.gui = gui
    state.window = window
    state.content = content
    state.status = status
    state.pill = pill

    local ctx = {
        cfg = cfg,
        hooks = hooks or {},
        menu = M,
    }

    for i = 1, #TABS do
        local def = TABS[i]
        local panel = widgets.scroll(content)
        panel.Name = "tab-" .. def.key
        panel.Visible = i == 1

        local ok, refresh = pcall(def.build, panel, ctx)
        if not ok then
            widgets.label(panel, def.label .. " tab failed:\n" .. tostring(refresh), 80, {
                color = colors.danger,
                size = 11,
                wrap = true,
                valign = Enum.TextYAlignment.Top,
            })
            refresh = nil
        end
        state.tabs[i] = {
            def = def,
            panel = panel,
            refresh = refresh,
            button = state.buttons[i],
        }
    end

    pill.MouseButton1Click:Connect(function()
        M.show()
    end)

    selectTab(1)
    return true
end

function M.open(cfg, hooks)
    if state.gui then
        M.show()
        return true
    end

    cfg = cfg or {}
    local merged = cfg
    if not merged.version then
        merged = {}
        for key, value in pairs(config.defaults) do
            merged[key] = value
        end
        for key, value in pairs(cfg) do
            merged[key] = value
        end
    end

    state.cfg = merged
    state.hooks = hooks or {}
    teleport.setConfig(merged)
    movement.setup()

    local parent = targetGui()
    if not parent then
        return false, "no PlayerGui or CoreGui"
    end

    local ok, err = pcall(buildWindow, parent, merged, state.hooks)
    if not ok then
        local broken = state.gui
        state.gui = nil
        state.window = nil
        state.content = nil
        state.status = nil
        state.pill = nil
        state.tabs = {}
        state.buttons = {}
        if broken then
            pcall(function()
                broken:Destroy()
            end)
        end
        return false, tostring(err)
    end

    local UIS = refs.UserInputService
    if UIS and not state.keyConn then
        state.keyConn = UIS.InputBegan:Connect(function(input, processed)
            if processed then
                return
            end
            local okKey, key = pcall(function()
                return Enum.KeyCode[tostring((state.cfg and state.cfg.menu_key) or "RightShift")]
            end)
            if okKey and key and input.KeyCode == key then
                M.toggle()
            end
        end)
    end

    if not state.refreshLoop then
        state.refreshLoop = true
        sched.spawn(function()
            while state.gui do
                if state.window and state.window.Visible then
                    local tab = state.tabs[state.active]
                    if tab and tab.refresh then
                        local okRefresh, errRefresh = pcall(tab.refresh)
                        if not okRefresh then
                            log.warn("menu refresh: " .. tostring(errRefresh))
                        end
                    end
                    pcall(updateStatus)
                end
                sched.wait(1)
            end
            state.refreshLoop = false
        end)
    end

    M.show()
    return true
end

function M.hide()
    if state.window then
        state.window.Visible = false
    end
    if state.pill then
        state.pill.Visible = true
    end
end

function M.show()
    if state.window then
        state.window.Visible = true
    end
    if state.pill then
        state.pill.Visible = false
    end
    selectTab(state.active)
end

function M.close()
    M.hide()
end

function M.toggle()
    if not state.gui then
        return M.open(state.cfg, state.hooks)
    end
    if state.window and state.window.Visible then
        M.hide()
    else
        M.show()
    end
end

function M.isOpen()
    return state.window ~= nil and state.window.Visible == true
end

function M.isBuilt()
    return state.gui ~= nil
end

function M.destroy()
    if state.keyConn then
        pcall(function()
            state.keyConn:Disconnect()
        end)
        state.keyConn = nil
    end
    local gui = state.gui
    state.gui = nil
    state.window = nil
    state.content = nil
    state.status = nil
    state.pill = nil
    state.tabs = {}
    state.buttons = {}
    state.active = 1
    if gui then
        pcall(function()
            gui:Destroy()
        end)
    end
    log.info("menu destroyed")
    return true
end

return M

-- Minimal in-game menu for the capture session.
-- One window, three actions: start, stop and save, copy output path.
local M = {}

local refs = __require("services.refs")
local env = __require("core.env")
local log = __require("core.log")
local sched = __require("core.sched")
local capture = __require("capture.session")

local COLORS = {
    bg = Color3.fromRGB(20, 20, 24),
    panel = Color3.fromRGB(30, 30, 36),
    text = Color3.fromRGB(236, 236, 240),
    muted = Color3.fromRGB(155, 155, 165),
    accent = Color3.fromRGB(52, 168, 110),
    danger = Color3.fromRGB(168, 62, 62),
    button = Color3.fromRGB(46, 46, 54),
    line = Color3.fromRGB(58, 58, 68),
}

local state = {
    gui = nil,
    cfg = nil,
    status = nil,
    path = nil,
    start = nil,
    stop = nil,
    busy = false,
}

local function new(class, props, parent)
    local inst = Instance.new(class)
    for key, value in pairs(props or {}) do
        inst[key] = value
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

local function actionButton(parent, text, y, color, onClick)
    local button = new("TextButton", {
        Size = UDim2.new(1, -24, 0, 34),
        Position = UDim2.new(0, 12, 0, y),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        Text = text,
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 14,
        AutoButtonColor = true,
    }, parent)
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
    button.MouseButton1Click:Connect(function()
        local ok, err = pcall(onClick)
        if not ok then
            log.error("menu: " .. tostring(err))
        end
    end)
    return button
end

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

local function refresh()
    if not state.gui or not state.status then
        return
    end
    if state.busy then
        return
    end

    local stats = capture.stats()
    state.status.Text = string.format(
        "parts %d  |  cp %d\nplayers %d  |  remotes %d\nspy %s  |  scans %d",
        stats.parts,
        stats.checkpoints,
        stats.players,
        stats.remotes,
        stats.spy and "ON" or "off",
        stats.scans
    )

    if stats.active then
        state.start.Text = "Capture running..."
        state.start.BackgroundColor3 = COLORS.button
    else
        state.start.Text = "Start capture"
        state.start.BackgroundColor3 = COLORS.accent
    end

    local path = stats.exported or stats.root
    if path then
        state.path.Text = (stats.exported and "saved: " or "live: ") .. path
        state.path.TextColor3 = stats.exported and COLORS.accent or COLORS.muted
    else
        state.path.Text = "no capture yet"
        state.path.TextColor3 = COLORS.muted
    end
end

function M.open(cfg)
    M.close()
    state.cfg = cfg or {}
    state.busy = false

    local parent = targetGui()
    if not parent then
        return false, "no PlayerGui or CoreGui"
    end

    local gui = new("ScreenGui", {
        Name = "server-dumb-menu",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 9999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, parent)

    local frame = new("Frame", {
        Name = "Main",
        Size = UDim2.new(0, 300, 0, 306),
        Position = UDim2.new(0, 24, 0, 24),
        BackgroundColor3 = COLORS.bg,
        BorderSizePixel = 0,
    }, gui)
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
    new("UIStroke", { Color = COLORS.line, Thickness = 1 }, frame)

    local header = new("Frame", {
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
    }, frame)
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, header)

    new("TextLabel", {
        Size = UDim2.new(1, -44, 1, 0),
        Position = UDim2.new(0, 12, 0, 0),
        BackgroundTransparency = 1,
        Text = "server-dumb  |  capture",
        TextColor3 = COLORS.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
    }, header)

    local close = new("TextButton", {
        Size = UDim2.new(0, 26, 0, 26),
        Position = UDim2.new(1, -30, 0, 4),
        BackgroundColor3 = COLORS.button,
        BorderSizePixel = 0,
        Text = "X",
        TextColor3 = COLORS.muted,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        AutoButtonColor = true,
    }, header)
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, close)

    local status = new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 62),
        Position = UDim2.new(0, 12, 0, 44),
        BackgroundTransparency = 1,
        Text = "parts 0  |  cp 0\nplayers 0  |  remotes 0\nspy off  |  scans 0",
        TextColor3 = COLORS.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        Font = Enum.Font.Code,
        TextSize = 13,
    }, frame)

    local start = actionButton(frame, "Start capture", 112, COLORS.accent, function()
        if state.busy then
            return
        end
        if capture.isActive() then
            log.info("menu: capture already running")
            return
        end
        state.busy = true
        state.status.Text = "starting capture..."
        sched.spawn(function()
            local called, ok, root = pcall(capture.start, state.cfg)
            state.busy = false
            if not called then
                log.error("menu: start crashed: " .. tostring(ok))
            elseif ok then
                log.info("menu: capture on -> " .. tostring(root))
            else
                log.warn("menu: start failed: " .. tostring(root))
            end
            refresh()
        end)
    end)

    local stop = actionButton(frame, "Stop & save", 152, COLORS.danger, function()
        if state.busy then
            return
        end
        if not capture.isActive() then
            log.info("menu: no active capture")
            return
        end
        state.busy = true
        state.status.Text = "saving capture..."
        sched.spawn(function()
            local called, root, stats = pcall(capture.stop, state.cfg)
            state.busy = false
            if not called then
                log.error("menu: save crashed: " .. tostring(root))
            elseif root then
                log.info("menu: saved -> " .. tostring(root) .. " | parts " .. tostring(stats and stats.parts or "?"))
            else
                log.warn("menu: save failed")
            end
            refresh()
        end)
    end)

    actionButton(frame, "Copy output path", 192, COLORS.button, function()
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
        log.info("menu: path -> " .. path)
    end)

    new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 18),
        Position = UDim2.new(0, 12, 0, 234),
        BackgroundTransparency = 1,
        Text = "start -> climb to summit -> stop & save",
        TextColor3 = COLORS.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.Gotham,
        TextSize = 12,
    }, frame)

    local pathLabel = new("TextLabel", {
        Size = UDim2.new(1, -24, 0, 46),
        Position = UDim2.new(0, 12, 0, 254),
        BackgroundTransparency = 1,
        Text = "no capture yet",
        TextColor3 = COLORS.muted,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        Font = Enum.Font.Code,
        TextSize = 11,
    }, frame)

    local dragging = false
    local dragStart = nil
    local startPos = nil
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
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
            frame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end)

    close.MouseButton1Click:Connect(function()
        M.close()
    end)

    state.gui = gui
    state.status = status
    state.path = pathLabel
    state.start = start
    state.stop = stop

    refresh()
    sched.spawn(function()
        while state.gui do
            pcall(refresh)
            sched.wait(1)
        end
    end)

    return true
end

function M.close()
    local gui = state.gui
    state.gui = nil
    state.status = nil
    state.path = nil
    state.start = nil
    state.stop = nil
    if gui then
        pcall(function()
            gui:Destroy()
        end)
    end
end

function M.isOpen()
    return state.gui ~= nil
end

return M

-- Small widget kit for the menu panels. Everything is built from plain
-- Roblox instances, no external UI library.
local M = {}

local refs = __require("services.refs")
local theme = __require("ui.theme")

local colors = theme.colors
local fonts = theme.fonts

local order = setmetatable({}, { __mode = "k" })

local function track(parent, inst)
    local nextOrder = (order[parent] or 0) + 1
    order[parent] = nextOrder
    inst.LayoutOrder = nextOrder
end

function M.new(class, props, parent)
    local inst = Instance.new(class)
    for key, value in pairs(props or {}) do
        inst[key] = value
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

function M.corner(inst, radius)
    return M.new("UICorner", {
        CornerRadius = UDim.new(0, radius or 6),
    }, inst)
end

function M.stroke(inst, color, thickness)
    return M.new("UIStroke", {
        Color = color or colors.line,
        Thickness = thickness or 1,
    }, inst)
end

function M.padding(parent, value)
    local pad = value or theme.pad
    return M.new("UIPadding", {
        PaddingTop = UDim.new(0, pad),
        PaddingBottom = UDim.new(0, pad),
        PaddingLeft = UDim.new(0, pad),
        PaddingRight = UDim.new(0, pad),
    }, parent)
end

function M.list(parent, gap)
    return M.new("UIListLayout", {
        Padding = UDim.new(0, gap or theme.gap),
        SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Left,
    }, parent)
end

function M.scroll(parent)
    local scroll = M.new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        ScrollBarImageColor3 = colors.line,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, parent)
    M.list(scroll, theme.gap)
    M.padding(scroll, theme.pad)
    return scroll
end

function M.label(parent, text, height, opts)
    opts = opts or {}
    local label = M.new("TextLabel", {
        Size = UDim2.new(1, 0, 0, height or 20),
        BackgroundTransparency = 1,
        Text = text or "",
        TextColor3 = opts.color or colors.text,
        TextXAlignment = opts.align or Enum.TextXAlignment.Left,
        TextYAlignment = opts.valign or Enum.TextYAlignment.Center,
        TextWrapped = opts.wrap == true,
        Font = opts.font or fonts.body,
        TextSize = opts.size or 12,
    }, parent)
    track(parent, label)
    return label
end

function M.section(parent, text)
    return M.label(parent, text, 22, {
        color = colors.accent2,
        font = fonts.bold,
        size = 12,
    })
end

function M.note(parent, text, height)
    return M.label(parent, text, height or 30, {
        color = colors.muted,
        size = 11,
        wrap = true,
        valign = Enum.TextYAlignment.Top,
    })
end

local function clickable(button, onClick)
    button.MouseButton1Click:Connect(function()
        local ok, err = pcall(onClick)
        if not ok then
            warn("[server-dumb] menu click: " .. tostring(err))
        end
    end)
end

function M.button(parent, text, height, color, onClick)
    local button = M.new("TextButton", {
        Size = UDim2.new(1, 0, 0, height or 32),
        BackgroundColor3 = color or colors.button,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.text,
        Font = fonts.medium,
        TextSize = 13,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 6)
    track(parent, button)
    clickable(button, onClick)
    return button
end

function M.row(parent, height)
    local row = M.new("Frame", {
        Size = UDim2.new(1, 0, 0, height or 30),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)
    track(parent, row)
    return row
end

function M.listFrame(parent, gap)
    local frame = M.new("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)
    track(parent, frame)
    M.list(frame, gap or 4)
    return frame
end

function M.listButton(parent, text, height, color, onClick)
    local button = M.new("TextButton", {
        Size = UDim2.new(1, 0, 0, height or 30),
        BackgroundColor3 = color or colors.panel,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Font = fonts.medium,
        TextSize = 11,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 5)
    M.new("UIPadding", {
        PaddingLeft = UDim.new(0, 10),
        PaddingRight = UDim.new(0, 10),
    }, button)
    track(parent, button)
    clickable(button, onClick)
    return button
end

function M.smallButton(parent, text, position, size, color, onClick)
    local button = M.new("TextButton", {
        Size = size or UDim2.new(0, 64, 0, 24),
        Position = position or UDim2.new(1, -64, 0, 3),
        BackgroundColor3 = color or colors.button,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.text,
        Font = fonts.medium,
        TextSize = 11,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 4)
    clickable(button, onClick)
    return button
end

function M.toggle(parent, text, initial, onChanged)
    local row = M.row(parent, 30)
    local label = M.label(row, text, 30, {
        size = 12,
        color = colors.text,
    })
    label.Size = UDim2.new(1, -54, 1, 0)

    local trackFrame = M.new("Frame", {
        Size = UDim2.new(0, 44, 0, 22),
        Position = UDim2.new(1, -44, 0.5, -11),
        BackgroundColor3 = colors.button,
        BorderSizePixel = 0,
    }, row)
    M.corner(trackFrame, 11)

    local knob = M.new("Frame", {
        Size = UDim2.new(0, 18, 0, 18),
        Position = UDim2.new(0, 2, 0, 2),
        BackgroundColor3 = colors.text,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, trackFrame)
    M.corner(knob, 9)

    local value = false
    local function set(newValue, silent)
        value = newValue == true
        trackFrame.BackgroundColor3 = value and colors.accent or colors.button
        knob.Position = UDim2.new(0, value and 24 or 2, 0, 2)
        if not silent and onChanged then
            local ok, err = pcall(onChanged, value)
            if not ok then
                warn("[server-dumb] toggle: " .. tostring(err))
            end
        end
    end

    local click = M.new("TextButton", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 3,
    }, row)
    clickable(click, function()
        set(not value)
    end)

    set(initial == true, true)
    return {
        frame = row,
        get = function()
            return value
        end,
        set = set,
    }
end

function M.slider(parent, text, minValue, maxValue, initial, step, onChanged)
    local frame = M.new("Frame", {
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
    }, parent)
    track(parent, frame)

    M.label(frame, text, 18, {
        size = 12,
        color = colors.text,
    })

    local valueLabel = M.new("TextLabel", {
        Size = UDim2.new(0, 80, 0, 18),
        Position = UDim2.new(1, -80, 0, 0),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = colors.accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        Font = fonts.code,
        TextSize = 12,
    }, frame)

    local bar = M.new("Frame", {
        Size = UDim2.new(1, -8, 0, 8),
        Position = UDim2.new(0, 0, 0, 28),
        BackgroundColor3 = colors.panel2,
        BorderSizePixel = 0,
    }, frame)
    M.corner(bar, 4)

    local fill = M.new("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = colors.accent,
        BorderSizePixel = 0,
    }, bar)
    M.corner(fill, 4)

    local knob = M.new("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        Position = UDim2.new(0, -6, 0.5, -6),
        BackgroundColor3 = colors.text,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, bar)
    M.corner(knob, 6)

    local value = minValue
    local dragging = false

    local function set(newValue, silent)
        newValue = tonumber(newValue) or minValue
        newValue = math.max(minValue, math.min(maxValue, newValue))
        if step and step > 0 then
            newValue = minValue + math.floor((newValue - minValue) / step + 0.5) * step
            newValue = math.max(minValue, math.min(maxValue, newValue))
        end
        value = newValue
        local alpha = 0
        if maxValue > minValue then
            alpha = (value - minValue) / (maxValue - minValue)
        end
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, -6, 0.5, -6)
        valueLabel.Text = string.format("%d", math.floor(value + 0.5))
        if not silent and onChanged then
            local ok, err = pcall(onChanged, value)
            if not ok then
                warn("[server-dumb] slider: " .. tostring(err))
            end
        end
    end

    local function setFromX(x)
        local width = bar.AbsoluteSize.X
        if width <= 0 then
            return
        end
        local alpha = (x - bar.AbsolutePosition.X) / width
        alpha = math.max(0, math.min(1, alpha))
        set(minValue + (maxValue - minValue) * alpha)
    end

    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            setFromX(input.Position.X)
        end
    end)

    local UIS = refs.UserInputService
    if UIS then
        UIS.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromX(input.Position.X)
            end
        end)
        UIS.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
    end

    set(initial or minValue, true)
    return {
        frame = frame,
        get = function()
            return value
        end,
        set = set,
    }
end

function M.textbox(parent, placeholder, initial, onDone)
    local box = M.new("TextBox", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = colors.panel,
        BorderSizePixel = 0,
        Text = initial or "",
        PlaceholderText = placeholder or "",
        PlaceholderColor3 = colors.muted,
        TextColor3 = colors.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ClearTextOnFocus = false,
        Font = fonts.code,
        TextSize = 12,
    }, parent)
    M.corner(box, 5)
    M.stroke(box, colors.line, 1)
    M.new("UIPadding", {
        PaddingLeft = UDim.new(0, 8),
        PaddingRight = UDim.new(0, 8),
    }, box)
    track(parent, box)
    box.FocusLost:Connect(function(enterPressed)
        if onDone then
            local ok, err = pcall(onDone, box.Text, enterPressed)
            if not ok then
                warn("[server-dumb] textbox: " .. tostring(err))
            end
        end
    end)
    return box
end

function M.tabButton(parent, text, x, width, onClick)
    local button = M.new("TextButton", {
        Size = UDim2.new(0, width, 1, 0),
        Position = UDim2.new(0, x, 0, 0),
        BackgroundColor3 = colors.button,
        BorderSizePixel = 0,
        Text = text or "",
        TextColor3 = colors.muted,
        Font = fonts.medium,
        TextSize = 12,
        AutoButtonColor = true,
    }, parent)
    M.corner(button, 5)
    clickable(button, onClick)
    return {
        frame = button,
        setActive = function(active)
            button.BackgroundColor3 = active and colors.panel2 or colors.button
            button.TextColor3 = active and colors.text or colors.muted
            button.Font = active and fonts.bold or fonts.medium
        end,
    }
end

function M.clear(parent)
    local children = parent:GetChildren()
    for i = 1, #children do
        pcall(function()
            children[i]:Destroy()
        end)
    end
    order[parent] = 0
end

return M

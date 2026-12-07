-- Shared palette for every menu panel.
local M = {}

M.colors = {
    bg = Color3.fromRGB(17, 17, 21),
    panel = Color3.fromRGB(26, 26, 32),
    panel2 = Color3.fromRGB(35, 35, 43),
    text = Color3.fromRGB(238, 238, 243),
    muted = Color3.fromRGB(150, 150, 162),
    accent = Color3.fromRGB(62, 190, 132),
    accent2 = Color3.fromRGB(88, 152, 236),
    danger = Color3.fromRGB(214, 86, 86),
    warning = Color3.fromRGB(226, 178, 84),
    button = Color3.fromRGB(45, 45, 55),
    line = Color3.fromRGB(58, 58, 70),
    shadow = Color3.fromRGB(8, 8, 10),
}

M.fonts = {
    body = Enum.Font.Gotham,
    medium = Enum.Font.GothamMedium,
    bold = Enum.Font.GothamBold,
    code = Enum.Font.Code,
}

M.pad = 8
M.gap = 6

return M

-- Core helpers: safe reads, rounding, naming, hashing.
local M = {}

local function safeCall(fn, default)
    local ok, value = pcall(fn)
    if ok then
        return value
    end
    return default
end

function M.safeGet(inst, prop, default)
    local ok, value = pcall(function()
        return inst[prop]
    end)
    if ok and value ~= nil then
        return value
    end
    return default
end

function M.classOf(inst)
    return safeCall(function()
        return inst.ClassName
    end, "Unknown")
end

function M.nameOf(inst)
    return safeCall(function()
        return inst.Name
    end, "?")
end

function M.fullName(inst)
    return safeCall(function()
        return inst:GetFullName()
    end, M.nameOf(inst))
end

function M.childrenOf(inst)
    return safeCall(function()
        return inst:GetChildren()
    end, {})
end

function M.isa(inst, class)
    return safeCall(function()
        return inst:IsA(class)
    end, false) == true
end

function M.round(n, places)
    if type(n) ~= "number" or n ~= n then
        return 0
    end
    local mult = 10 ^ (places or 3)
    return math.floor(n * mult + 0.5) / mult
end

function M.trim(text, limit)
    if type(text) ~= "string" then
        return text
    end
    if #text <= limit then
        return text
    end
    return text:sub(1, limit) .. "...<trimmed " .. tostring(#text - limit) .. " chars>"
end

function M.hash(text)
    if type(text) ~= "string" then
        text = tostring(text)
    end
    local h = 2166136261
    for i = 1, #text do
        h = h + string.byte(text, i)
        h = h % 4294967296
        h = h * 16777619
        h = h % 4294967296
    end
    return string.format("%08x", h)
end

function M.safeFileName(fullPath, maxLen)
    local name = tostring(fullPath)
    name = name:gsub("[^%w%-_%.]", "_")
    name = name:gsub("_+", "_")
    local limit = maxLen or 100
    if #name > limit then
        name = name:sub(#name - limit + 1)
    end
    if name == "" then
        name = "unnamed"
    end
    return name
end

function M.countKeys(tbl)
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

function M.isoNow()
    return safeCall(function()
        return os.date("!%Y-%m-%dT%H:%M:%SZ")
    end, "unknown")
end

function M.stampNow()
    return safeCall(function()
        return os.date("%Y-%m-%dT%H-%M-%S")
    end, "run")
end

function M.typeOf(value)
    if typeof then
        return typeof(value)
    end
    return type(value)
end

function M.colorToTable(color)
    if M.typeOf(color) ~= "Color3" then
        return tostring(color)
    end
    local ok, r, g, b = pcall(function()
        return color.R, color.G, color.B
    end)
    if not ok then
        return "?"
    end
    return { M.round(r, 3), M.round(g, 3), M.round(b, 3) }
end

function M.vectorToTable(vec, places)
    if M.typeOf(vec) ~= "Vector3" then
        return tostring(vec)
    end
    local ok, x, y, z = pcall(function()
        return vec.X, vec.Y, vec.Z
    end)
    if not ok then
        return "?"
    end
    return { M.round(x, places or 3), M.round(y, places or 3), M.round(z, places or 3) }
end

return M

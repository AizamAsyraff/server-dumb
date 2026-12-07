-- Small dependency-free JSON encoder.
-- Handles nested tables, arrays, strings, numbers, booleans, nil.
-- Roblox datatypes are stringified through tostring(); Instances should be
-- converted by callers before they reach the encoder.
local M = {}

local ESCAPE = {
    ['"'] = '\\"',
    ["\\"] = "\\\\",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

local MAX_STRING = 262144
local MAX_DEPTH = 48

local function escape(text)
    local out = {}
    for i = 1, #text do
        local ch = text:sub(i, i)
        local byte = string.byte(ch)
        local mapped = ESCAPE[ch]
        if mapped then
            out[#out + 1] = mapped
        elseif byte < 32 then
            out[#out + 1] = string.format("\\u%04x", byte)
        else
            out[#out + 1] = ch
        end
    end
    return table.concat(out)
end

local function number(n)
    if n ~= n or n == math.huge or n == -math.huge then
        return "null"
    end
    if n == math.floor(n) and math.abs(n) < 1e15 then
        return string.format("%.0f", n)
    end
    return string.format("%.14g", n)
end

local function isArray(tbl)
    local count = 0
    for key in pairs(tbl) do
        if type(key) ~= "number" or key ~= math.floor(key) or key < 1 then
            return false, 0
        end
        count = count + 1
    end
    if count == 0 then
        return false, 0
    end
    for i = 1, count do
        if tbl[i] == nil then
            return false, 0
        end
    end
    return true, count
end

local function keyName(key)
    if type(key) == "string" then
        return key
    end
    return tostring(key)
end

local function value(v, depth, indent, seen, pretty)
    if v == nil then
        return "null"
    end
    local t = type(v)
    if t == "boolean" then
        return v and "true" or "false"
    end
    if t == "number" then
        return number(v)
    end
    if t == "string" then
        if #v > MAX_STRING then
            v = v:sub(1, MAX_STRING) .. "<trimmed>"
        end
        return '"' .. escape(v) .. '"'
    end
    if t ~= "table" then
        local ok, str = pcall(tostring, v)
        if not ok then
            str = "<unserializable>"
        end
        return '"' .. escape(str) .. '"'
    end
    if depth >= MAX_DEPTH then
        return '"<max-depth>"'
    end
    if seen[v] then
        return '"<cycle>"'
    end
    seen[v] = true

    local arr, count = isArray(v)
    local out
    local childIndent = pretty and (indent .. "  ") or ""

    if arr then
        if count == 0 then
            out = "[]"
        else
            local parts = {}
            for i = 1, count do
                parts[i] = value(v[i], depth + 1, childIndent, seen, pretty)
            end
            if pretty then
                out = "[\n" .. childIndent .. table.concat(parts, ",\n" .. childIndent) .. "\n" .. indent .. "]"
            else
                out = "[" .. table.concat(parts, ",") .. "]"
            end
        end
    else
        local keys = {}
        for key in pairs(v) do
            keys[#keys + 1] = key
        end
        table.sort(keys, function(a, b)
            return keyName(a) < keyName(b)
        end)
        if #keys == 0 then
            out = "{}"
        else
            local parts = {}
            for i = 1, #keys do
                local key = keys[i]
                local encoded = value(v[key], depth + 1, childIndent, seen, pretty)
                local pair
                if pretty then
                    pair = '"' .. escape(keyName(key)) .. '": ' .. encoded
                else
                    pair = '"' .. escape(keyName(key)) .. '":' .. encoded
                end
                parts[i] = pair
            end
            if pretty then
                out = "{\n" .. childIndent .. table.concat(parts, ",\n" .. childIndent) .. "\n" .. indent .. "}"
            else
                out = "{" .. table.concat(parts, ",") .. "}"
            end
        end
    end

    seen[v] = nil
    return out
end

function M.encode(data, pretty)
    return value(data, 0, "", {}, pretty == true)
end

function M.line(data)
    return M.encode(data, false) .. "\n"
end

return M

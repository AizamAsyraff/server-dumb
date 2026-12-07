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

-- ------------------------------------------------------------------ decode
-- Small recursive-descent decoder for the JSON written by this tool. It
-- returns value on success and value, error on failure. Null is decoded as
-- nil, which is fine for reading checkpoints and remote arguments.

local ESCAPES = {
    ['"'] = '"',
    ["\\"] = "\\",
    ["/"] = "/",
    ["b"] = "\b",
    ["f"] = "\f",
    ["n"] = "\n",
    ["r"] = "\r",
    ["t"] = "\t",
}

local function decodeError(message, position)
    error(message .. " at " .. tostring(position), 0)
end

local function skipSpace(text, position)
    while true do
        local ch = text:sub(position, position)
        if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
            position = position + 1
        else
            return position
        end
    end
end

local function utf8Char(code)
    if code < 128 then
        return string.char(code)
    end
    if code < 2048 then
        return string.char(
            192 + math.floor(code / 64),
            128 + (code % 64)
        )
    end
    if code < 65536 then
        return string.char(
            224 + math.floor(code / 4096),
            128 + (math.floor(code / 64) % 64),
            128 + (code % 64)
        )
    end
    return "?"
end

local function parseString(text, position)
    local out = {}
    position = position + 1
    while true do
        local ch = text:sub(position, position)
        if ch == "" then
            decodeError("unterminated string", position)
        end
        if ch == '"' then
            return table.concat(out), position + 1
        end
        if ch == "\\" then
            local esc = text:sub(position + 1, position + 1)
            if esc == "u" then
                local code = tonumber(text:sub(position + 2, position + 5), 16)
                if not code then
                    decodeError("bad unicode escape", position)
                end
                out[#out + 1] = utf8Char(code)
                position = position + 6
            else
                local mapped = ESCAPES[esc]
                if not mapped then
                    decodeError("bad escape", position)
                end
                out[#out + 1] = mapped
                position = position + 2
            end
        else
            out[#out + 1] = ch
            position = position + 1
        end
    end
end

local function parseNumber(text, position)
    local start = position
    while true do
        local ch = text:sub(position, position)
        if ch == "" or not ch:match("[%d%+%-%.eE]") then
            break
        end
        position = position + 1
    end
    local numberValue = tonumber(text:sub(start, position - 1))
    if not numberValue then
        decodeError("bad number", start)
    end
    return numberValue, position
end

local parseValue

local function parseArray(text, position)
    local out = {}
    position = skipSpace(text, position)
    if text:sub(position, position) == "]" then
        return out, position + 1
    end
    while true do
        local item, nextPosition = parseValue(text, position)
        out[#out + 1] = item
        position = skipSpace(text, nextPosition)
        local ch = text:sub(position, position)
        if ch == "]" then
            return out, position + 1
        end
        if ch ~= "," then
            decodeError("expected , or ]", position)
        end
        position = position + 1
    end
end

local function parseObject(text, position)
    local out = {}
    position = skipSpace(text, position)
    if text:sub(position, position) == "}" then
        return out, position + 1
    end
    while true do
        position = skipSpace(text, position)
        if text:sub(position, position) ~= '"' then
            decodeError("expected key", position)
        end
        local key
        key, position = parseString(text, position)
        position = skipSpace(text, position)
        if text:sub(position, position) ~= ":" then
            decodeError("expected :", position)
        end
        local item, nextPosition = parseValue(text, position + 1)
        if item ~= nil then
            out[key] = item
        end
        position = skipSpace(text, nextPosition)
        local ch = text:sub(position, position)
        if ch == "}" then
            return out, position + 1
        end
        if ch ~= "," then
            decodeError("expected , or }", position)
        end
        position = position + 1
    end
end

parseValue = function(text, position)
    position = skipSpace(text, position)
    local ch = text:sub(position, position)
    if ch == "{" then
        return parseObject(text, position + 1)
    end
    if ch == "[" then
        return parseArray(text, position + 1)
    end
    if ch == '"' then
        return parseString(text, position)
    end
    if ch == "t" then
        if text:sub(position, position + 3) ~= "true" then
            decodeError("bad literal", position)
        end
        return true, position + 4
    end
    if ch == "f" then
        if text:sub(position, position + 4) ~= "false" then
            decodeError("bad literal", position)
        end
        return false, position + 5
    end
    if ch == "n" then
        if text:sub(position, position + 3) ~= "null" then
            decodeError("bad literal", position)
        end
        return nil, position + 4
    end
    if ch == "-" or ch:match("%d") then
        return parseNumber(text, position)
    end
    decodeError("unexpected character", position)
end

function M.decode(text)
    if type(text) ~= "string" then
        return nil, "expected a string"
    end
    local ok, result = pcall(function()
        local decoded, position = parseValue(text, 1)
        position = skipSpace(text, position)
        if position <= #text then
            decodeError("trailing characters", position)
        end
        return decoded
    end)
    if ok then
        return result
    end
    return nil, tostring(result)
end

return M

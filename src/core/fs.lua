-- Filesystem layer. Uses executor file APIs when present and degrades to
-- console reporting when they are not.
local M = {}

local env = __require("core.env")
local log = __require("core.log")

M.writeSupport = env.writefile ~= nil
M.folderSupport = env.isfolder ~= nil and env.makefolder ~= nil

local made = {}
local warned = {}

local function normalize(path)
    return tostring(path):gsub("\\", "/")
end

function M.parentOf(path)
    return normalize(path):match("^(.*)/[^/]+$")
end

function M.mkdir(path)
    path = normalize(path)
    if path == "" then
        return false
    end
    if made[path] then
        return true
    end
    local ok = true
    local built = ""
    for part in path:gmatch("[^/]+") do
        if built == "" then
            built = part
        else
            built = built .. "/" .. part
        end
        local exists = false
        if env.isfolder then
            local pok, value = pcall(env.isfolder, built)
            exists = pok and value == true
        end
        if not exists then
            if env.makefolder then
                local pok = pcall(env.makefolder, built)
                if not pok then
                    ok = false
                end
            else
                ok = false
            end
        end
    end
    made[path] = ok
    return ok
end

local function fallback(path, content)
    if warned[path] then
        return
    end
    warned[path] = true
    local size = #tostring(content or "")
    log.warn("no writefile: skipped " .. tostring(path) .. " (" .. tostring(size) .. " bytes)")
end

function M.write(path, content)
    path = normalize(path)
    content = tostring(content or "")
    if not M.writeSupport then
        fallback(path, content)
        return false, "writefile unavailable"
    end
    local parent = M.parentOf(path)
    if parent then
        M.mkdir(parent)
    end
    local ok, err = pcall(env.writefile, path, content)
    if not ok then
        log.error("write failed: " .. path .. " -> " .. tostring(err))
        return false, err
    end
    return true
end

function M.append(path, content)
    path = normalize(path)
    content = tostring(content or "")
    if not M.writeSupport then
        fallback(path, content)
        return false, "writefile unavailable"
    end
    local parent = M.parentOf(path)
    if parent then
        M.mkdir(parent)
    end
    if env.appendfile then
        local ok, err = pcall(env.appendfile, path, content)
        if ok then
            return true
        end
        log.warn("append failed: " .. path .. " -> " .. tostring(err))
    end
    local existing = ""
    if env.readfile then
        local ok, data = pcall(env.readfile, path)
        if ok and type(data) == "string" then
            existing = data
        end
    end
    return M.write(path, existing .. content)
end

function M.read(path)
    path = normalize(path)
    if not env.readfile then
        return nil
    end
    local ok, data = pcall(env.readfile, path)
    if ok and type(data) == "string" then
        return data
    end
    return nil
end

function M.exists(path)
    path = normalize(path)
    if not env.readfile then
        return false
    end
    local ok, data = pcall(env.readfile, path)
    return ok and type(data) == "string"
end

return M

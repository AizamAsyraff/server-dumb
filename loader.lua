-- server-dumb loader.
-- Usage:
--   local boot = loadstring(game:HttpGet(BASE .. "/loader.lua"))()
--   boot({ spy = true })
local BASE_URL = "https://raw.githubusercontent.com/AizamAsyraff/server-dumb/refs/heads/main"

local function fetch(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    return nil, "fetch failed: " .. tostring(url)
end

local function boot(cfg)
    cfg = cfg or {}
    local genv = _G
    if type(getgenv) == "function" then
        local ok, value = pcall(getgenv)
        if ok and type(value) == "table" then
            genv = value
        end
    end

    local previousManual = genv.SERVER_DUMB_MANUAL
    local previousConfig = genv.SERVER_DUMB_CONFIG
    genv.SERVER_DUMB_MANUAL = true
    genv.SERVER_DUMB_CONFIG = cfg

    local body, err = fetch(BASE_URL .. "/dist/server-dumb.lua")
    if not body then
        genv.SERVER_DUMB_MANUAL = previousManual
        genv.SERVER_DUMB_CONFIG = previousConfig
        error(tostring(err), 0)
    end

    local chunk, loadErr = loadstring(body)
    if not chunk then
        genv.SERVER_DUMB_MANUAL = previousManual
        genv.SERVER_DUMB_CONFIG = previousConfig
        error("dist load failed: " .. tostring(loadErr), 0)
    end

    local ok, api = pcall(chunk)
    genv.SERVER_DUMB_MANUAL = previousManual
    genv.SERVER_DUMB_CONFIG = previousConfig

    if not ok then
        error("dist run failed: " .. tostring(api), 0)
    end
    if type(api) ~= "table" or type(api.run) ~= "function" then
        error("dist did not return the server-dumb api", 0)
    end

    local versionBody = fetch(BASE_URL .. "/VERSION")
    if versionBody then
        local remoteVersion = versionBody:gsub("%s+$", "")
        if remoteVersion ~= api.version then
            print("[server-dumb] version mismatch: remote " .. remoteVersion .. " loaded " .. tostring(api.version))
        end
    end

    return api.run(cfg)
end

return boot

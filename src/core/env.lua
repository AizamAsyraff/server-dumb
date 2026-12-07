-- Executor capability detection. Every optional API is folded through pcall
-- so a missing function degrades instead of aborting the run.
local M = {}

local genv = _G
do
    local ok, value = pcall(function()
        if type(getgenv) == "function" then
            return getgenv()
        end
        return _G
    end)
    if ok and type(value) == "table" then
        genv = value
    end
end
M.genv = genv

local function lookup(name)
    local ok, value = pcall(function()
        return genv[name]
    end)
    if ok and type(value) == "function" then
        return value
    end
    ok, value = pcall(function()
        return _G[name]
    end)
    if ok and type(value) == "function" then
        return value
    end
    return nil
end

M.lookup = lookup

M.writefile = lookup("writefile")
M.readfile = lookup("readfile")
M.appendfile = lookup("appendfile")
M.isfolder = lookup("isfolder")
M.makefolder = lookup("makefolder")
M.delfile = lookup("delfile")
M.listfiles = lookup("listfiles")

M.getrawmetatable = lookup("getrawmetatable")
M.setreadonly = lookup("setreadonly")
M.hookmetamethod = lookup("hookmetamethod")
M.newcclosure = lookup("newcclosure")
M.getnamecallmethod = lookup("getnamecallmethod")
M.getscriptbytecode = lookup("getscriptbytecode")
M.decompile = lookup("decompile")
M.identifyexecutor = lookup("identifyexecutor")
M.setclipboard = lookup("setclipboard") or lookup("toclipboard")

M.executorName = "unknown"
M.executorVersion = ""
if M.identifyexecutor then
    local ok, name, version = pcall(M.identifyexecutor)
    if ok and name then
        M.executorName = tostring(name)
        M.executorVersion = tostring(version or "")
    end
end

local taskLib
do
    local ok, value = pcall(function()
        return task
    end)
    if ok and type(value) == "table" then
        taskLib = value
    end
end
M.task = taskLib

M.wait = (taskLib and taskLib.wait) or lookup("wait") or function() end
M.spawn = (taskLib and taskLib.spawn) or function(fn)
    local co = coroutine.create(fn)
    coroutine.resume(co)
    return co
end

M.tick = lookup("tick") or os.clock

local CAPABILITY_NAMES = {
    "writefile",
    "readfile",
    "appendfile",
    "isfolder",
    "makefolder",
    "delfile",
    "getrawmetatable",
    "setreadonly",
    "hookmetamethod",
    "newcclosure",
    "getnamecallmethod",
    "getscriptbytecode",
    "decompile",
    "setclipboard",
}

function M.capabilityList()
    local list = {}
    for i = 1, #CAPABILITY_NAMES do
        local name = CAPABILITY_NAMES[i]
        list[name] = lookup(name) ~= nil
    end
    return list
end

function M.httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    return nil
end

return M

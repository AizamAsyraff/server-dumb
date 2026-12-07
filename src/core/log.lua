-- Leveled console logger with a small ring buffer for summaries.
local M = {}

M.level = 1

local history = {}
local MAX_HISTORY = 500

local function push(kind, message)
    local line = "[server-dumb][" .. kind .. "] " .. tostring(message)
    history[#history + 1] = line
    if #history > MAX_HISTORY then
        table.remove(history, 1)
    end
    if kind == "error" then
        warn(line)
    else
        print(line)
    end
end

function M.setLevel(level)
    if type(level) == "number" then
        M.level = level
    end
end

function M.info(message)
    if M.level >= 1 then
        push("info", message)
    end
end

function M.debug(message)
    if M.level >= 2 then
        push("debug", message)
    end
end

function M.warn(message)
    if M.level >= 1 then
        push("warn", message)
    end
end

function M.error(message)
    push("error", message)
end

function M.historyText()
    return table.concat(history, "\n")
end

return M

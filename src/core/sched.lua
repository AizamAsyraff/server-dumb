-- Scheduler helpers: cooperative yields and sleeps.
local M = {}

local env = __require("core.env")

local counter = 0

function M.wait(seconds)
    if type(seconds) == "number" and seconds > 0 then
        env.wait(seconds)
    else
        env.wait()
    end
end

function M.maybeYield(step)
    counter = counter + 1
    local limit = step or 500
    if counter >= limit then
        counter = 0
        env.wait()
    end
end

function M.spawn(fn)
    return env.spawn(fn)
end

return M

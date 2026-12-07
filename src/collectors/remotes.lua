-- Static registry of network-facing remotes reachable from the client.
local M = {}

local util = __require("core.util")

local REMOTE_CLASSES = {
    RemoteEvent = true,
    RemoteFunction = true,
    UnreliableRemoteEvent = true,
}

function M.collect(nodes)
    local out = {}
    local truncated = false
    local maxItems = 20000

    for i = 1, #nodes do
        local inst = nodes[i]
        local class = util.classOf(inst)
        if REMOTE_CLASSES[class] then
            if #out >= maxItems then
                truncated = true
                break
            end
            local parent = util.safeGet(inst, "Parent", nil)
            out[#out + 1] = {
                path = util.fullName(inst),
                name = util.nameOf(inst),
                class = class,
                parent_path = parent and util.fullName(parent) or nil,
                parent_class = parent and util.classOf(parent) or nil,
            }
        end
    end

    return out, truncated
end

return M

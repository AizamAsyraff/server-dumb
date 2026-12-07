-- Output layout and file writing.
local M = {}

local fs = __require("core.fs")
local util = __require("core.util")
local json = __require("core.json")

function M.prepare(cfg)
    local base = cfg.base or "server-dumb"
    local stamp = util.stampNow()
    local root = string.format("%s/%s/%s", base, tostring(game.PlaceId), stamp)
    local paths = {
        base = base,
        root = root,
        scripts = root .. "/scripts",
        spy = root .. "/spy",
    }
    fs.mkdir(paths.root)
    fs.mkdir(paths.scripts)
    fs.mkdir(paths.spy)
    return paths
end

function M.writeText(path, text)
    return fs.write(path, text)
end

function M.writeJson(path, data, pretty)
    return fs.write(path, json.encode(data, pretty == true))
end

function M.writeScripts(entries, paths)
    local index = {}
    local used = {}

    for i = 1, #entries do
        local entry = entries[i]
        local base = util.safeFileName(entry.path, 90)
        local name = base
        local suffix = 1
        while used[name] do
            suffix = suffix + 1
            name = base .. "_" .. tostring(suffix)
        end
        used[name] = true

        local relative
        if entry.source then
            relative = "scripts/" .. name .. ".lua"
            fs.write(paths.root .. "/" .. relative, entry.source)
        else
            relative = "scripts/" .. name .. ".txt"
            local body = table.concat({
                "-- class: " .. tostring(entry.class),
                "-- path: " .. tostring(entry.path),
                "-- " .. tostring(entry.note or "source unavailable"),
                "-- bytecode bytes: " .. tostring(entry.bytes or 0),
            }, "\n") .. "\n"
            fs.write(paths.root .. "/" .. relative, body)
        end

        index[#index + 1] = {
            path = entry.path,
            class = entry.class,
            file = relative,
            via = entry.via,
            bytes = entry.bytes,
            note = entry.note,
        }
    end

    fs.write(paths.root .. "/scripts_index.json", json.encode(index, true))
    return index
end

return M

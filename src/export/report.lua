-- Manifest and human-readable summary builders.
local M = {}

local util = __require("core.util")

function M.manifest(ctx, cfg, paths)
    return {
        tool = "server-dumb",
        label = "replicated-dump",
        schema = cfg.schema or 1,
        version = cfg.version or "unknown",
        generated_at = util.isoNow(),
        place = ctx.meta,
        executor = ctx.executor,
        capabilities = ctx.capabilities,
        counts = ctx.counts,
        truncation = ctx.truncated,
        errors = ctx.errors,
        output = paths and paths.root or nil,
    }
end

local function countLine(label, value)
    return string.format("| %s | %s |", label, tostring(value))
end

function M.summary(ctx, cfg, paths)
    local lines = {}
    local function add(text)
        lines[#lines + 1] = text
    end

    add("# server-dumb summary")
    add("")
    add("Label: replicated-dump (client-visible data only; server-only services are not reachable).")
    add("")
    add("## Identity")
    add("")
    add("| field | value |")
    add("| --- | --- |")
    add(countLine("place_id", ctx.meta and ctx.meta.place_id))
    add(countLine("game_id", ctx.meta and ctx.meta.game_id))
    add(countLine("job_id", ctx.meta and ctx.meta.job_id))
    add(countLine("place_version", ctx.meta and ctx.meta.place_version))
    add(countLine("streaming_enabled", ctx.meta and ctx.meta.streaming_enabled))
    add(countLine("player_count", ctx.meta and ctx.meta.player_count))
    add("")
    add("## Executor")
    add("")
    add("| field | value |")
    add("| --- | --- |")
    add(countLine("name", ctx.executor and ctx.executor.name))
    add(countLine("version", ctx.executor and ctx.executor.version))
    add("")
    add("## Counts")
    add("")
    add("| item | count |")
    add("| --- | --- |")
    add(countLine("instances", ctx.counts.instances))
    add(countLine("parts", ctx.counts.parts))
    add(countLine("scripts", ctx.counts.scripts))
    add(countLine("attributes/tags", ctx.counts.attrs))
    add(countLine("assets", ctx.counts.assets))
    add(countLine("players", ctx.counts.players))
    add(countLine("remotes", ctx.counts.remotes))
    add("")

    local truncated = {}
    for key, value in pairs(ctx.truncated) do
        if value then
            truncated[#truncated + 1] = tostring(key)
        end
    end
    if #truncated > 0 then
        add("## Truncation")
        add("")
        add("Caps hit: " .. table.concat(truncated, ", ") .. ". Raise the matching limit in config and rerun.")
        add("")
    end

    if ctx.errors and #ctx.errors > 0 then
        add("## Errors")
        add("")
        for i = 1, #ctx.errors do
            local item = ctx.errors[i]
            add("- " .. tostring(item.stage) .. ": " .. tostring(item.error))
        end
        add("")
    end

    add("## Output")
    add("")
    add("Root: `" .. tostring(paths and paths.root or "unavailable") .. "`")
    add("")
    add("- `meta.json`, `manifest.json`: identity and run metadata")
    add("- `tree.txt`: readable instance tree")
    add("- `parts.json`: BasePart geometry")
    add("- `remotes.json`: static remote registry")
    add("- `assets.json`: asset IDs")
    add("- `attrs.json`: attributes and tags")
    add("- `players.json`: player snapshot")
    add("- `lighting.json`: lighting and atmosphere")
    add("- `scripts/`: recovered source or bytecode notes")
    add("- `spy/remotes.jsonl`: live remote calls when spy is enabled")
    add("- `probes.json`: behavior probe results when enabled")
    add("")
    add("## Next moves")
    add("")
    add("- Set `spy = true` in config and replay interactions to capture remote shapes.")
    add("- Set `probe = true` only when a kick is acceptable; probes move the character.")
    add("- For streaming maps, set `stream_passes` to 2 or 3 and walk the map between passes.")
    add("- Write a plugin per PlaceId to extract game-specific leaks from the dump.")
    add("")

    return table.concat(lines, "\n")
end

return M

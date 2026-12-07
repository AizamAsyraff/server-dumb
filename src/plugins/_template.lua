-- server-dumb plugin template.
-- Copy this file, host it, and pass the raw URL as cfg.plugin_url.
-- The plugin runs after the dump finishes and may return a JSON-encodable
-- table, which is written to plugin_output.json.
--
-- Available ctx fields:
--   meta, nodes, tree, parts, scripts, attrs, assets, players, lighting,
--   remotes, counts, truncated, errors, paths
return function(ctx, cfg)
    local readable = {}
    for i = 1, #ctx.scripts do
        local entry = ctx.scripts[i]
        if entry.source then
            readable[#readable + 1] = {
                path = entry.path,
                bytes = #entry.source,
                via = entry.via,
            }
        end
    end
    return {
        readable_scripts = readable,
    }
end

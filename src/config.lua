-- Version and default configuration for server-dumb.
local M = {}

M.name = "server-dumb"
M.version = "1.1.0"
M.schema = 1

M.defaults = {
    base = "server-dumb",
    menu = true,
    capture_interval = 1,
    capture_rescan = 20,
    capture_autosave = 30,
    capture_max_parts = 120000,
    capture_spy = true,
    capture_landmark_roots = { "SummitKitSistem" },
    export_on_stop = true,
    max_instances = 250000,
    max_depth = 64,
    max_parts = 60000,
    max_scripts = 250,
    max_attrs = 20000,
    max_assets = 5000,
    yield_every = 500,
    stream_passes = nil,
    spy = false,
    spy_seconds = 0,
    probe = false,
    verbose = false,
    plugin_url = nil,
    collect = {
        tree = true,
        parts = true,
        scripts = true,
        attrs = true,
        assets = true,
        players = true,
        lighting = true,
        remotes = true,
    },
}

return M

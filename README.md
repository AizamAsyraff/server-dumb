# server-dumb

Client-side replicated dump for Roblox, built for executor use.

Label: **replicated-dump**. It walks everything the client can see and writes
it to structured files. It does not and cannot read server-only services.

## What it collects

| Artifact | Contents |
| --- | --- |
| `meta.json` | PlaceId, GameId, JobId, creator, players, streaming flag |
| `tree.txt` | Readable instance tree |
| `parts.json` | BasePart geometry: position, rotation, size, material |
| `remotes.json` | Static registry of RemoteEvent / RemoteFunction |
| `assets.json` | Asset IDs from sounds, images, meshes, animations |
| `attrs.json` | Attributes and CollectionService tags |
| `players.json` | Player snapshot with health, position, ping |
| `lighting.json` | Lighting, Atmosphere, Sky |
| `scripts/` | Recovered source, or bytecode notes when source is locked |
| `spy/remotes.jsonl` | Live remote calls when spy is enabled |
| `probes.json` | Behavior probe results when enabled |
| `manifest.json` | Run metadata, capabilities, truncation flags |
| `summary.md` | Human report of the run |

## Layout

```
server-dumb/
  loader.lua              optional configurable loader
  VERSION
  src/                    readable modules
  dist/server-dumb.lua    single-file build for loadstring
  tools/build.ps1         rebuild dist from src
```

## Build

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build.ps1
```

Edit `src/`, run the build, commit `dist/server-dumb.lua`.

## GitHub loadstring

Replace `USER/REPO` with your repository.

Direct, autorun with defaults:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/USER/REPO/main/dist/server-dumb.lua"))()
```

With configuration:

```lua
local boot = loadstring(game:HttpGet("https://raw.githubusercontent.com/USER/REPO/main/loader.lua"))()
boot({ spy = true, max_parts = 80000 })
```

Update `BASE_URL` inside `loader.lua` once. Direct dist loading stays available
and ignores the loader.

## Configuration

| Key | Default | Meaning |
| --- | --- | --- |
| `base` | `server-dumb` | Output folder inside the executor workspace |
| `max_instances` | 250000 | Instance walk cap |
| `max_depth` | 64 | Tree depth cap |
| `max_parts` | 60000 | BasePart cap |
| `max_scripts` | 250 | Script file cap |
| `max_attrs` | 20000 | Attribute/tag record cap |
| `max_assets` | 5000 | Unique asset ID cap |
| `yield_every` | 500 | Instances between yields |
| `stream_passes` | auto | Tree passes; 2 when StreamingEnabled |
| `spy` | false | Hook remotes after the dump |
| `spy_seconds` | 0 | Auto-stop spy after N seconds; 0 keeps it running |
| `probe` | false | Run movement probes; can trip anti-cheat |
| `verbose` | false | Extra logging |
| `plugin_url` | nil | Raw URL of a plugin chunk |
| `collect.*` | true | Toggle individual artifacts |

Configuration merges over defaults. Example:

```lua
boot({
    spy = true,
    spy_seconds = 120,
    collect = { scripts = false, assets = false },
})
```

## Output location

Files are written relative to the executor workspace:

```
server-dumb/<PlaceId>/<YYYY-MM-DDTHH-MM-SS>/
```

The repository itself lives wherever you cloned it. Dumps do not write to the
repo path unless `base` is set to an absolute path the executor can access.

## Reuse across maps

Nothing in the pipeline hardcodes a game or map name. Every collector reads
the live replicated tree, so the same build runs on any place. For
game-specific extraction, write a plugin:

1. Copy `src/plugins/_template.lua`.
2. Return a function `(ctx, cfg)` that reads the dump and returns a table.
3. Host it and pass the raw URL as `plugin_url`.

`ctx` exposes `meta`, `nodes`, `tree`, `parts`, `scripts`, `attrs`, `assets`,
`players`, `lighting`, `remotes`, `counts`, `truncated`, `errors`, `paths`.

## Executor support

The tool degrades instead of failing:

- No `writefile`: artifacts are skipped and warned; the run continues.
- No `getrawmetatable` / `getnamecallmethod`: spy is unavailable; static
  remote registry still works.
- No `getscriptbytecode` or `decompile`: scripts are listed with a note.
- No `isfolder` / `makefolder`: writes may fail; the run reports it.

`manifest.json` records which capabilities were present.

## Operating notes

- Default run is read-only. Spy adds a metatable hook; stop it with
  `_G.SERVER_DUMB.stopSpy()` or rely on `spy_seconds`.
- Probe moves the local character and restores it. Use only when a kick is
  acceptable.
- Streaming maps need `stream_passes >= 2` and manual movement between passes;
  the merged node list unions the passes.
- If a map updates, rerun and diff. Map-specific plugins may need new paths.

## The honest boundary

Replicated data only. `ServerScriptService`, `ServerStorage`, and server-side
validation never reach the client, so no client tool can dump them. What ships
here is the full client-visible surface plus behavior measurements, which is
what every working Roblox cheat is actually built on.

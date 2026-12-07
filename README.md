# server-dumb

Client-side replicated dump for Roblox, built for executor use.

Label: **replicated-dump**. It walks everything the client can see and writes
it to structured files. It does not and cannot read server-only services.

Two ways to use it:

- **Capture menu** (default): run the script, press **Start capture**, play the
  map, then press **Stop & save**. Built for streaming maps where the full map
  only exists after you move through it.
- **Full dump**: set `menu = false` to walk the currently replicated tree and
  export it in one pass.

## Quick start

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/AizamAsyraff/server-dumb/refs/heads/main/dist/server-dumb.lua"))()
```

A small window opens. Flow:

1. **Start capture**
2. Climb or walk through the map. Parts stream in and are recorded.
3. **Stop & save**
4. Open the printed output folder.

Capture also records remote calls, checkpoints, and a rolling player snapshot.
`Copy output path` puts the folder path on the clipboard when the executor
supports it.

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
| `spy/remotes.jsonl` | Live remote calls captured during a run |
| `captured_parts.json` | Capture mode: every BasePart seen while moving |
| `captured_tree.txt` | Capture mode: readable path tree of captured parts |
| `checkpoints.json` | Capture mode: `CP n` / `Basecamp` positions and `TP` offsets |
| `landmarks.json` | Capture mode: parts under `capture_landmark_roots` |
| `live/` | Capture mode: rolling checkpoint, count, and player snapshots |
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

The loader already points at `AizamAsyraff/server-dumb`.

Menu mode (default):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/AizamAsyraff/server-dumb/refs/heads/main/dist/server-dumb.lua"))()
```

Full dump without the menu:

```lua
local boot = loadstring(game:HttpGet("https://raw.githubusercontent.com/AizamAsyraff/server-dumb/refs/heads/main/loader.lua"))()
boot({ menu = false })
```

Direct dist, headless:

```lua
getgenv().SERVER_DUMB_CONFIG = { menu = false }
loadstring(game:HttpGet("https://raw.githubusercontent.com/AizamAsyraff/server-dumb/refs/heads/main/dist/server-dumb.lua"))()
```

Use the `refs/heads/main` form when GitHub's `main` raw cache is stale.

## Configuration

| Key | Default | Meaning |
| --- | --- | --- |
| `base` | `server-dumb` | Output folder inside the executor workspace |
| `menu` | `true` | Open the capture menu instead of running a full dump |
| `capture_interval` | 1 | Seconds between capture loop checks |
| `capture_rescan` | 20 | Seconds between full workspace rescans |
| `capture_autosave` | 30 | Seconds between live snapshot writes |
| `capture_max_parts` | 120000 | Capture BasePart cap |
| `capture_spy` | `true` | Start the remote spy with capture |
| `capture_landmark_roots` | `{"SummitKitSistem"}` | Workspace folders copied to `landmarks.json` |
| `export_on_stop` | `true` | Write the final files when capture stops |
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
    menu = false,
    spy = true,
    spy_seconds = 120,
    collect = { scripts = false, assets = false },
})
```

Capture example with a different output base:

```lua
boot({
    base = "my-dumps",
    capture_landmark_roots = { "SummitKitSistem", "Checkpoints" },
})
```

## Output location

Files are written relative to the executor workspace:

```
server-dumb/<PlaceId>/<YYYY-MM-DDTHH-MM-SS>/
server-dumb/<PlaceId>/<YYYY-MM-DDTHH-MM-SS>/live/   (while capture runs)
server-dumb/<PlaceId>/<YYYY-MM-DDTHH-MM-SS>/spy/    (remote calls)
```

The repository itself lives wherever you cloned it. Dumps do not write to the
repo path unless `base` is set to an absolute path the executor can access.

## Reuse across maps

Nothing in the pipeline hardcodes a game or map name. Every collector reads
the live replicated tree, so the same build runs on any place. Capture tracks
checkpoint-shaped names (`CP 1`, `Checkpoint 1`, `Basecamp`) anywhere under
`Workspace`, and copies the folders listed in `capture_landmark_roots` to
`landmarks.json`. Change that list for a different map.

For game-specific extraction, write a plugin:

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

- Default run opens the capture menu. Set `menu = false` for a one-pass dump.
- Capture is read-only. The remote spy adds a metatable hook; it starts with
  capture and stops on save. API: `_G.SERVER_DUMB.startCapture()`,
  `stopCapture()`, `captureStats()`.
- Probe moves the local character and restores it. Use only when a kick is
  acceptable.
- Streaming maps are handled by capture mode. Start before you move, then stop
  after you reach the far side of the map.
- If a map updates, rerun and diff. Map-specific plugins may need new paths.

## The honest boundary

Replicated data only. `ServerScriptService`, `ServerStorage`, and server-side
validation never reach the client, so no client tool can dump them. What ships
here is the full client-visible surface plus behavior measurements, which is
what every working Roblox cheat is actually built on.

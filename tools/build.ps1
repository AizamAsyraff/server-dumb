param(
    [string]$Root = ""
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($Root)) {
    $Root = Split-Path -Parent $PSScriptRoot
}
$Root = (Resolve-Path $Root).Path

$src = Join-Path $Root "src"
$distDir = Join-Path $Root "dist"
$outFile = Join-Path $distDir "server-dumb.lua"

if (-not (Test-Path $src)) {
    throw "missing src directory: $src"
}

$order = @(
    "core/util.lua",
    "core/json.lua",
    "core/env.lua",
    "core/log.lua",
    "core/sched.lua",
    "core/fs.lua",
    "services/refs.lua",
    "services/meta.lua",
    "config.lua",
    "collectors/tree.lua",
    "collectors/parts.lua",
    "collectors/scripts.lua",
    "collectors/attrs.lua",
    "collectors/assets.lua",
    "collectors/players.lua",
    "collectors/lighting.lua",
    "collectors/remotes.lua",
    "spy/remote_spy.lua",
    "spy/probe.lua",
    "export/writer.lua",
    "export/report.lua",
    "capture/session.lua",
    "features/teleport.lua",
    "features/movement.lua",
    "features/player_tools.lua",
    "features/remote_tools.lua",
    "ui/theme.lua",
    "ui/widgets.lua",
    "ui/tabs/capture.lua",
    "ui/tabs/teleport.lua",
    "ui/tabs/movement.lua",
    "ui/tabs/players.lua",
    "ui/tabs/remotes.lua",
    "ui/tabs/info.lua",
    "ui/menu.lua",
    "init.lua"
)

$sb = New-Object System.Text.StringBuilder

$stamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

[void]$sb.AppendLine("-- server-dumb build")
[void]$sb.AppendLine("-- generated: $stamp")
[void]$sb.AppendLine("-- do not edit dist directly; edit src/ and run tools/build.ps1")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("local __defs = {}")
[void]$sb.AppendLine("local __cache = {}")
[void]$sb.AppendLine("local __loading = {}")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("local function __define(name, factory)")
[void]$sb.AppendLine("    __defs[name] = factory")
[void]$sb.AppendLine("end")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("local function __require(name)")
[void]$sb.AppendLine("    local cached = __cache[name]")
[void]$sb.AppendLine("    if cached ~= nil then")
[void]$sb.AppendLine("        return cached")
[void]$sb.AppendLine("    end")
[void]$sb.AppendLine("    if __loading[name] then")
[void]$sb.AppendLine("        error(""module cycle: "" .. name)")
[void]$sb.AppendLine("    end")
[void]$sb.AppendLine("    local factory = __defs[name]")
[void]$sb.AppendLine("    if not factory then")
[void]$sb.AppendLine("        error(""unknown module: "" .. name)")
[void]$sb.AppendLine("    end")
[void]$sb.AppendLine("    __loading[name] = true")
[void]$sb.AppendLine("    local ok, result = pcall(factory)")
[void]$sb.AppendLine("    __loading[name] = nil")
[void]$sb.AppendLine("    if not ok then")
[void]$sb.AppendLine("        error(""module failed: "" .. name .. "" -> "" .. tostring(result), 0)")
[void]$sb.AppendLine("    end")
[void]$sb.AppendLine("    __cache[name] = result")
[void]$sb.AppendLine("    return result")
[void]$sb.AppendLine("end")
[void]$sb.AppendLine("")

foreach ($rel in $order) {
    $path = Join-Path $src ($rel -replace '/', [IO.Path]::DirectorySeparatorChar)
    if (-not (Test-Path $path)) {
        throw "missing module: $rel"
    }
    $name = ($rel -replace '\\', '/') -replace '\.lua$', ''
    $name = $name -replace '/', '.'
    $content = [IO.File]::ReadAllText($path).TrimEnd()

    [void]$sb.AppendLine("-- ============================================================")
    [void]$sb.AppendLine("-- module: $name")
    [void]$sb.AppendLine("-- ============================================================")
    [void]$sb.AppendLine("__define(""$name"", function()")
    [void]$sb.AppendLine($content)
    [void]$sb.AppendLine("end)")
    [void]$sb.AppendLine("")
}

[void]$sb.AppendLine("-- ============================================================")
[void]$sb.AppendLine("-- bootstrap")
[void]$sb.AppendLine("-- ============================================================")
[void]$sb.AppendLine("local __api = __require(""init"")")
[void]$sb.AppendLine("local __genv = _G")
[void]$sb.AppendLine("do")
[void]$sb.AppendLine("    local ok, value = pcall(function()")
[void]$sb.AppendLine("        if type(getgenv) == ""function"" then")
[void]$sb.AppendLine("            return getgenv()")
[void]$sb.AppendLine("        end")
[void]$sb.AppendLine("        return _G")
[void]$sb.AppendLine("    end)")
[void]$sb.AppendLine("    if ok and type(value) == ""table"" then")
[void]$sb.AppendLine("        __genv = value")
[void]$sb.AppendLine("    end")
[void]$sb.AppendLine("end")
[void]$sb.AppendLine("__genv.SERVER_DUMB = __api")
[void]$sb.AppendLine("if not __genv.SERVER_DUMB_MANUAL then")
[void]$sb.AppendLine("    local ok, err = pcall(__api.run, __genv.SERVER_DUMB_CONFIG)")
[void]$sb.AppendLine("    if not ok then")
[void]$sb.AppendLine("        warn(""[server-dumb] "" .. tostring(err))")
[void]$sb.AppendLine("    end")
[void]$sb.AppendLine("end")
[void]$sb.AppendLine("return __api")

$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.Directory]::CreateDirectory($distDir) | Out-Null
[IO.File]::WriteAllText($outFile, $sb.ToString(), $utf8)

$size = (Get-Item $outFile).Length
Write-Host "built: $outFile"
Write-Host "bytes: $size"
Write-Host "modules: $($order.Count)"

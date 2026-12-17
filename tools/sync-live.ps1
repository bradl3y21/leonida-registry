# Sync Leonida Registry (+ the vendored phone-kit handset runtime) into the isolated BOOTLEG install.
# VISE hot-reloads top-level scripts\*.luau while the game is running; plugins and the phone-kit host
# are only copied when BOOTLEG is closed. Set BOOTLEG_LIVE_ROOT to override the default data folder.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$liveRoot = if ($env:BOOTLEG_LIVE_ROOT) { $env:BOOTLEG_LIVE_ROOT } else { Join-Path $env:LOCALAPPDATA 'Project-Kovak' }
$live = Join-Path $liveRoot 'scripts'
$livePlugins = Join-Path $liveRoot 'plugins'
foreach ($p in @($live, (Join-Path $live 'lib'), $livePlugins)) {
    if (-not (Test-Path $p)) { throw "Live install path missing: $p" }
}
if (-not (Test-Path (Join-Path $live 'lib\ui_kit_draw.luau'))) {
    throw 'VISE scripts\lib\ui_kit_draw.luau is missing; phone-kit needs VISE 0.5.2 or newer'
}
$running = [bool](Get-Process bootleg -ErrorAction SilentlyContinue)
if ($running) {
    Write-Warning 'BOOTLEG is running: syncing scripts only (VISE hot reload). Close the game before syncing plugins/host.'
}
$src = Join-Path $root 'scripts'

# 1. Game logic script + static data module (scripts/lib)
Copy-Item -Force (Join-Path $src 'leonida_registry.luau') (Join-Path $live 'leonida_registry.luau')
Copy-Item -Force (Join-Path $src 'lib\leonida_registry_data.luau') (Join-Path $live 'lib\leonida_registry_data.luau')

# 2. Map sprite icons (game-side picture_load assets)
$srcMap = Join-Path $src 'leonida_registry'
$dstMap = Join-Path $live 'leonida_registry'
if (Test-Path $dstMap) { Remove-Item -Recurse -Force $dstMap }
Copy-Item -Recurse -Force $srcMap $dstMap

# 3. phone-kit runtime + SDK + apps + web assets (served to the handset WebView2)
Copy-Item -Force (Join-Path $src 'phone_kit_runtime.luau') (Join-Path $live 'phone_kit_runtime.luau')
$srcPk = Join-Path $src 'phone_kit'
$dstPk = Join-Path $live 'phone_kit'
if (Test-Path $dstPk) { Remove-Item -Recurse -Force $dstPk }
Copy-Item -Recurse -Force $srcPk $dstPk

# 4. phone-kit plugin + web host (only while the game is closed)
if (-not $running) {
    Copy-Item -Force (Join-Path $root 'plugins\phone-kit.asi') (Join-Path $livePlugins 'phone-kit.asi')
    $dstHostDir = Join-Path $livePlugins 'PhoneKit'
    New-Item -ItemType Directory -Force $dstHostDir | Out-Null
    Copy-Item -Force (Join-Path $root 'plugins\PhoneKit\phone-kit-host.exe') (Join-Path $dstHostDir 'phone-kit-host.exe')
}

$mapFiles = Get-ChildItem $dstMap -Recurse -File
$pkFiles = Get-ChildItem $dstPk -Recurse -File
Write-Host ("Synced script + {0} map icons + {1} phone-kit files ({2:N2} MB) -> {3}" -f $mapFiles.Count, $pkFiles.Count, ((($mapFiles + $pkFiles) | Measure-Object Length -Sum).Sum / 1MB), $live)
if (-not $running) { Write-Host 'Synced plugins\phone-kit.asi and plugins\PhoneKit\phone-kit-host.exe.' }
Write-Host 'Watch Project-Kovak\vise.log for phone-kit and leonida_registry: ready; phone_kit_host.log for the web host.'

# Package the mod as a VISE/BOOTLEG-importable ZIP.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$version = (Get-Content (Join-Path $root 'mods.json') -Raw | ConvertFrom-Json).version
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$zip = Join-Path $dist "leonida-registry-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Push-Location $root
try {
    Compress-Archive -Path 'mods.json','README.md','LICENSE','THIRD-PARTY-NOTICES.md','scripts','plugins' -DestinationPath $zip -CompressionLevel Optimal
} finally {
    Pop-Location
}
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash
Write-Output "Built $zip"
Write-Output "SHA256 $hash"

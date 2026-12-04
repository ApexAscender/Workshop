# A pull request that changes a pack has to raise its version. A released version is never built
# again, so without a new one the change would never reach anybody.

param([Parameter(Mandatory = $true)] [string] $Base)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

$changed = git diff --name-only "$Base...HEAD" -- packs | ForEach-Object { ($_ -split '/')[1] } | Sort-Object -Unique
$stale = @()
foreach ($id in $changed) {
    $folder = Join-Path $root "packs\$id"
    $json = Join-Path $folder 'mod.json'
    if (-not (Test-Path $json)) { $json = Join-Path $folder 'shaderpack.json' }
    if (-not (Test-Path $json)) { $json = Join-Path $folder 'pack.json' }
    # A pack that's gone, or has no json, is the build's problem to report
    if (-not (Test-Path $json)) { continue }
    $version = ([IO.File]::ReadAllText($json) | ConvertFrom-Json).version
    gh release view "$id-$version" *> $null
    if ($LASTEXITCODE -eq 0) { $stale += "$id $version" }
}
$global:LASTEXITCODE = 0
if ($stale.Count -gt 0) { throw "Already released, so these need a new version: $($stale -join ', ')" }

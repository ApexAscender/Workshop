# Builds every pack into -Out, and the examples into -Out\examples so they keep building but are
# never released. One pack that fails stops the lot.

param(
    [Parameter(Mandatory = $true)] [string] $Out,
    [string] $Commit = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$build = Join-Path $PSScriptRoot 'build-pack.ps1'
$examplesOut = Join-Path $Out 'examples'
New-Item -ItemType Directory -Path $examplesOut -Force | Out-Null

foreach ($folder in 'packs', 'examples') {
    $path = Join-Path $root $folder
    if (-not (Test-Path $path)) { continue }
    $target = if ($folder -eq 'packs') { $Out } else { $examplesOut }
    foreach ($pack in Get-ChildItem $path -Directory | Sort-Object Name) {
        & $build -Pack $pack.FullName -Out $target -Commit $Commit
    }
}

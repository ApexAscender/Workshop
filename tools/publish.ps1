# After a merge to main: releases each pack version that isn't out yet, then rewrites index.json
# from the releases. A version that's already out keeps its first build, so the index always
# matches what players already downloaded.

param([Parameter(Mandatory = $true)] [string] $Out)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$repo = $env:GITHUB_REPOSITORY
$utf8 = New-Object System.Text.UTF8Encoding($false)
$released = Join-Path $Out 'released'
New-Item -ItemType Directory -Path $released -Force | Out-Null

$entries = @()
foreach ($summary in Get-ChildItem $Out -Filter *.json -File | Sort-Object Name) {
    $pack = [IO.File]::ReadAllText($summary.FullName) | ConvertFrom-Json
    $tag = "$($pack.id)-$($pack.version)"
    gh release view $tag --repo $repo *> $null
    if ($LASTEXITCODE -eq 0) {
        gh release download $tag --repo $repo --pattern "$($pack.id).json" --dir $released --clobber
        if ($LASTEXITCODE -ne 0) { throw "Couldn't read $tag back" }
        $pack = [IO.File]::ReadAllText((Join-Path $released "$($pack.id).json")) | ConvertFrom-Json
    } else {
        gh release create $tag (Join-Path $Out $pack.file) $summary.FullName --repo $repo `
            --title "$($pack.name) $($pack.version)" --notes "Built from packs/$($pack.id) at $($pack.commit)."
        if ($LASTEXITCODE -ne 0) { throw "Couldn't release $tag" }
    }
    $entry = [ordered]@{
        id = $pack.id
        name = $pack.name
        kind = $pack.kind
        version = $pack.version
        author = $pack.author
        description = $pack.description
        url = "https://github.com/$repo/releases/download/$tag/$($pack.file)"
        sha256 = $pack.sha256
        source = "https://github.com/$repo/tree/$($pack.commit)/packs/$($pack.id)"
    }
    if ($pack.dll_sha256) { $entry.dll_sha256 = $pack.dll_sha256 }
    $entries += $entry
}

# ConvertTo-Json ends lines the Windows way, the repository keeps them as \n
$json = ([ordered]@{ packs = $entries } | ConvertTo-Json -Depth 4).Replace("`r`n", "`n") + "`n"
$indexPath = Join-Path $root 'index.json'
if ((Test-Path $indexPath) -and [IO.File]::ReadAllText($indexPath).Replace("`r`n", "`n") -eq $json) {
    Write-Host 'index.json is already up to date'
    return
}
[IO.File]::WriteAllText($indexPath, $json, $utf8)
git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git add index.json
git commit -m 'Update the index'
if ($LASTEXITCODE -ne 0) { throw "Couldn't commit the index" }
git push
if ($LASTEXITCODE -ne 0) { throw "Couldn't push the index" }

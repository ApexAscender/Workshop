# Builds one pack folder into the zip the game installs, plus <id>.json saying what went in it.
#
#   ./tools/build-pack.ps1 -Pack packs/lanterns -Out out
#
# A mod whose mod.json names a DLL gets it compiled here from src/, the same way for every mod:
# each .c and .cpp file in src/ against sdk/include, and nothing else. There's no way to run a
# build script of your own, and no way to ship a DLL you built yourself.
#
# A shader pack's passes are built the same way: each .comp in src/ becomes shaders/<name>.spv,
# against sdk/include/mlu, and a pack that brings its own SPIR-V is refused.

param(
    [Parameter(Mandatory = $true)] [string] $Pack,
    [Parameter(Mandatory = $true)] [string] $Out,
    [string] $Commit = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$pack = (Resolve-Path $Pack).Path
# .NET calls below don't know PowerShell's current folder, so every path is a full one
$Out = (New-Item -ItemType Directory -Path $Out -Force).FullName
$id = Split-Path $pack -Leaf
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Json([string] $path) {
    return [IO.File]::ReadAllText($path) | ConvertFrom-Json
}

# The compiler comes from Visual Studio's own setup script when it isn't on the path already
function Use-Msvc {
    if (Get-Command cl.exe -ErrorAction SilentlyContinue) { return }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'No Visual Studio with the C++ tools here' }
    $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
    cmd /c "`"$vcvars`" >nul 2>nul && set" | ForEach-Object {
        if ($_ -match '^([^=]+)=(.*)$') { Set-Item -Path "env:$($Matches[1])" -Value $Matches[2] }
    }
}

# GLSLANG wins, which is how the Workshop's own machines point at the copy get-glslang.ps1 checked
function Find-Glslang {
    if ($env:GLSLANG -and (Test-Path $env:GLSLANG)) { return $env:GLSLANG }
    $onPath = Get-Command glslangValidator.exe -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    if ($env:VULKAN_SDK -and (Test-Path (Join-Path $env:VULKAN_SDK 'Bin\glslangValidator.exe'))) {
        return Join-Path $env:VULKAN_SDK 'Bin\glslangValidator.exe'
    }
    $installed = Get-ChildItem 'C:\VulkanSDK\*\Bin\glslangValidator.exe' -ErrorAction SilentlyContinue | Sort-Object FullName -Descending
    if ($installed) { return $installed[0].FullName }
    throw 'No glslang here: install the Vulkan SDK, or set GLSLANG to a glslangValidator.exe'
}

if ($id -notmatch '^[a-z0-9_-]{1,32}$') { throw "$id`: a pack's folder is its id, lower case letters, digits, _ and - only" }

$modJson = Join-Path $pack 'mod.json'
$packJson = Join-Path $pack 'pack.json'
$shaderJson = Join-Path $pack 'shaderpack.json'
if (Test-Path $modJson) {
    $info = Read-Json $modJson
    $kind = 'mod'
    if ($info.kind -eq 'expansion') { throw "$id`: expansions come from the Marketplace, not the Workshop" }
} elseif (Test-Path $shaderJson) {
    $info = Read-Json $shaderJson
    $kind = 'shaderpack'
} elseif (Test-Path $packJson) {
    $info = Read-Json $packJson
    $kind = 'texturepack'
} else {
    throw "$id has none of mod.json, pack.json or shaderpack.json"
}
if ($info.id -ne $id) { throw "$id`: its json says the id is '$($info.id)', it has to be the folder's name" }
if (-not $info.version) { throw "$id has no version" }

$stage = Join-Path $Out "stage\$id"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null

# Everything but the source goes in the zip as it is
Get-ChildItem $pack -Recurse -File | ForEach-Object {
    $relative = $_.FullName.Substring($pack.Length + 1)
    if ($relative -like 'src\*') { return }
    $target = Join-Path $stage $relative
    New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
    Copy-Item $_.FullName $target
}

$dllHash = ''
if ($kind -eq 'mod' -and $info.native) {
    $dll = $info.native
    if ($dll -notmatch '^[A-Za-z0-9_.-]+\.dll$') { throw "$id`: native is a DLL's file name, like $id.dll" }
    $sourceFolder = Join-Path $pack 'src'
    $sources = @()
    if (Test-Path $sourceFolder) { $sources = @(Get-ChildItem $sourceFolder -Recurse -File -Include *.c, *.cpp | Sort-Object FullName) }
    if ($sources.Count -eq 0) { throw "$id names $dll but has no .c or .cpp files in src" }
    if (Test-Path (Join-Path $pack $dll)) { throw "$id`: $dll is built here from src, leave it out of the pack" }

    Use-Msvc
    $objects = Join-Path $Out "obj\$id"
    New-Item -ItemType Directory -Path $objects -Force | Out-Null
    # /Brepro leaves out timestamps, so the same source and compiler make the same bytes
    & cl.exe /nologo /LD /O2 /MT /W3 /EHsc /Brepro /DNDEBUG "/I$(Join-Path $root 'sdk\include')" "/Fo$objects\" `
        "/Fe$(Join-Path $stage $dll)" $sources.FullName /link /Brepro /INCREMENTAL:NO /DEBUG:NONE "/IMPLIB:$objects\$id.lib"
    if ($LASTEXITCODE -ne 0) { throw "$id didn't compile" }
    $dllHash = (Get-FileHash (Join-Path $stage $dll) -Algorithm SHA256).Hash.ToLower()
}

if ($kind -eq 'shaderpack') {
    $sourceFolder = Join-Path $pack 'src'
    $sources = @()
    if (Test-Path $sourceFolder) { $sources = @(Get-ChildItem $sourceFolder -File -Filter *.comp | Sort-Object Name) }
    if ($sources.Count -eq 0) { throw "$id is a shader pack with no .comp files in src" }
    if (Test-Path (Join-Path $pack 'shaders')) { throw "$id`: shaders\ is built here from src, leave it out of the pack" }

    $glslang = Find-Glslang
    $shaders = Join-Path $stage 'shaders'
    New-Item -ItemType Directory -Path $shaders -Force | Out-Null
    foreach ($source in $sources) {
        & $glslang -V "-I$(Join-Path $root 'sdk\include\mlu')" "-I$sourceFolder" -o (Join-Path $shaders "$($source.BaseName).spv") $source.FullName
        if ($LASTEXITCODE -ne 0) { throw "$id`: $($source.Name) didn't compile" }
    }
    # The game refuses anything else in a shader pack, so the Workshop never releases one it would
    $allowed = '.json', '.spv', '.png', '.txt', '.md'
    Get-ChildItem $stage -Recurse -File | ForEach-Object {
        if ($allowed -notcontains $_.Extension.ToLower()) { throw "$id`: $($_.Name) isn't something a shader pack can have" }
    }
}

# Stored, sorted and all dated the same, so a rebuild is the same zip
Add-Type -AssemblyName System.IO.Compression
$file = "$id-$($info.version).zip"
$zipPath = Join-Path $Out $file
if (Test-Path $zipPath) { Remove-Item $zipPath }
$stream = [IO.File]::Open($zipPath, [IO.FileMode]::CreateNew)
$zip = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
$stagePath = (Resolve-Path $stage).Path
$files = Get-ChildItem $stagePath -Recurse -File | Sort-Object { $_.FullName.Substring($stagePath.Length + 1).Replace('\', '/') } -Culture 'en-US'
foreach ($item in $files) {
    $name = $item.FullName.Substring($stagePath.Length + 1).Replace('\', '/')
    $entry = $zip.CreateEntry($name, [System.IO.Compression.CompressionLevel]::NoCompression)
    $entry.LastWriteTime = New-Object DateTimeOffset(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
    $writer = $entry.Open()
    $bytes = [IO.File]::ReadAllBytes($item.FullName)
    $writer.Write($bytes, 0, $bytes.Length)
    $writer.Dispose()
}
$zip.Dispose()
$stream.Dispose()

$authors = @($info.authors) -join ', '
$summary = [ordered]@{
    id = $id
    name = if ($info.name) { $info.name } else { $id }
    kind = $kind
    version = $info.version
    author = $authors
    description = if ($info.description) { $info.description } else { '' }
    file = $file
    sha256 = (Get-FileHash $zipPath -Algorithm SHA256).Hash.ToLower()
    commit = $Commit
}
if ($dllHash) { $summary.dll_sha256 = $dllHash }
[IO.File]::WriteAllText((Join-Path $Out "$id.json"), ($summary | ConvertTo-Json), $utf8)

$line = "$id $($info.version): $($summary.sha256)"
if ($dllHash) { $line += ", $($info.native) $dllHash" }
Write-Host $line

# Fetches the one glslang the Workshop builds shader packs with and checks it's the file Khronos
# released, then points GLSLANG at it for the steps after. The same compiler makes the same SPIR-V,
# so a pack's zip only changes when its source does.

$ErrorActionPreference = 'Stop'
$version = '16.6.0'
$sha256 = '82bf434e69b9bb4829de7e2b4bc2c5e7a7861e53d66cf75e5cc70f5f694a8d9b'
$url = "https://github.com/KhronosGroup/glslang/releases/download/$version/glslang-$version-windows-x86_64-release.zip"

$folder = Join-Path ([IO.Path]::GetTempPath()) "glslang-$version"
$zip = "$folder.zip"
Invoke-WebRequest $url -OutFile $zip
$got = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
if ($got -ne $sha256) { throw "glslang $version came down as $got, not $sha256" }
Expand-Archive $zip -DestinationPath $folder -Force

$exe = Get-ChildItem $folder -Recurse -File -Include glslangValidator.exe, glslang.exe | Sort-Object Name -Descending | Select-Object -First 1
if (-not $exe) { throw "glslang $version has no glslangValidator.exe in it" }
& $exe.FullName --version | Select-Object -First 1
if ($env:GITHUB_ENV) { "GLSLANG=$($exe.FullName)" | Out-File $env:GITHUB_ENV -Append -Encoding utf8 }
else { $env:GLSLANG = $exe.FullName }

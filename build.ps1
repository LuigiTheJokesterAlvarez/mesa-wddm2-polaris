$ErrorActionPreference = "Stop"
if ($PSScriptRoot) { Set-Location $PSScriptRoot }

if (-not (Test-Path "native.ini")) {
    $pythonPath = (Get-Command python -ErrorAction Stop).Source -replace '\\', '/'
    @"
[binaries]
python = '$pythonPath'
python3 = '$pythonPath'
"@ | Set-Content -Path "native.ini" -Encoding ASCII
}



# 1. Ensure VS 2022 Build Tools (C++ & Windows SDK)
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vsPath = if (Test-Path $vswhere) {
    & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
}

if (-not $vsPath) {
    Write-Host "Installing VS 2022 Build Tools (C++ & Windows SDK)..." -ForegroundColor Cyan
    winget install -e --id Microsoft.VisualStudio.2022.BuildTools --override "--passive --wait --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
    $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vsPath) { throw "MSVC Build Tools not found after install (a reboot may be needed)." }
}

$vcvars = Join-Path $vsPath "VC\Auxiliary\Build\vcvarsall.bat"
if (-not (Test-Path $vcvars)) { throw "vcvarsall.bat not found at $vcvars" }

# 2. Import x64 MSVC environment into PowerShell
Write-Host "Loading vcvarsall x64 from $vsPath..." -ForegroundColor Cyan
cmd /c "`"$vcvars`" x64 >nul && set" | ForEach-Object {
    if ($_ -match '^([^=]+)=(.*)$') {
        Set-Item -Path "Env:$($matches[1])" -Value $matches[2]
    }
}

# 3. Ensure Python build tools if missing on a fresh machine
if (-not (Get-Command meson -ErrorAction SilentlyContinue) -or -not (Get-Command ninja -ErrorAction SilentlyContinue)) {
    if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
        throw "Python is required to install meson/ninja/mako."
    }
    Write-Host "Installing meson, ninja, mako, pyyaml..." -ForegroundColor Cyan
    & python -m pip install --upgrade meson ninja mako pyyaml
}

# 4. Configure & build RADV (release + /arch:AVX2)
$mesonArgs = @(
    "setup", "build-radv",
    "--buildtype=release",
    "-Db_vscrt=md", "-Db_lto=false",
    "-Dplatforms=windows", "-Dgallium-drivers=", "-Dvulkan-drivers=amd", "-Dllvm=disabled",
    '-Dc_args=-wd4189 -wd4319 -wd4024 -wd4047 /arch:AVX2 -I../subprojects/DirectX-Headers-1.0/include',
    '-Dcpp_args=-wd4189 -wd4319 -wd4024 -wd4047 /arch:AVX2 -I../subprojects/DirectX-Headers-1.0/include'
)
if (Test-Path "native.ini") { $mesonArgs += "--native-file=native.ini" }
if (Test-Path "build-radv\meson-private\coredata.dat") { $mesonArgs += "--reconfigure" }

Write-Host "Configuring Meson..." -ForegroundColor Cyan
& meson @mesonArgs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "Building with Ninja..." -ForegroundColor Cyan
& ninja -C build-radv
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 5. Package portable driver + zip
$out = "dist\radv-polaris-wddm2"
Remove-Item $out, "$out.zip" -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $out | Out-Null

Copy-Item "build-radv\src\amd\vulkan\vulkan_radeon.dll" $out
Get-ChildItem "build-radv\subprojects" -Recurse -Filter *.dll | Copy-Item -Destination $out

$icd = Get-Content "build-radv\src\amd\vulkan\radeon_devenv_icd.x86_64.json" -Raw | ConvertFrom-Json
$icd.ICD.library_path = ".\vulkan_radeon.dll"
$json = $icd | ConvertTo-Json -Depth 5
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText((Join-Path (Resolve-Path $out) "radeon_icd.x86_64.json"), $json, $utf8NoBom)

$bat = @(
    '@echo off'
    'set "PATH=%~dp0;%PATH%"'
    'set "VK_ICD_FILENAMES=%~dp0radeon_icd.x86_64.json"'
    'set "VK_DRIVER_FILES=%~dp0radeon_icd.x86_64.json"'
    '%*'
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path (Resolve-Path $out) "run_with_radv.bat"), $bat, $utf8NoBom)

if ((Test-Path ".git") -and (Get-Command git -ErrorAction SilentlyContinue)) {
    & git diff --output="$out\polaris-wddm2.patch"
}

Compress-Archive -Path "$out\*" -DestinationPath "$out.zip" -Force
Write-Host "`nDone! Packaged at $out.zip" -ForegroundColor Green
Get-ChildItem $out, "$out.zip"
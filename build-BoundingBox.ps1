[CmdletBinding()]
param (
    [string]$SdkPath = "",
    [string]$SdkCommit = "a2bc80863d3a775e33b6bfeb9e3e0f1915a7f12e"
)

$ErrorActionPreference = "Stop"

function Test-SdkDir {
    param([string]$Dir)
    if (-not $Dir) { return $false }
    return (Test-Path (Join-Path $Dir "filter2.h")) -and (Test-Path (Join-Path $Dir "module2.h"))
}

function Resolve-SdkDir {
    param([string]$Dir)
    if (-not $Dir) { return $null }
    if (Test-SdkDir $Dir) { return $Dir }
    $nested = Join-Path $Dir "include\aviutl2_sdk"
    if (Test-SdkDir $nested) { return $nested }
    return $null
}

# 1. Detect or download the AviUtl2 SDK (unofficial mirror, pinned commit)
$sdk = Resolve-SdkDir $SdkPath
if (-not $sdk) { $sdk = Resolve-SdkDir $env:AVIUTL2_SDK }
if (-not $sdk) { $sdk = Resolve-SdkDir (Join-Path $PSScriptRoot "aviutl2_sdk") }
if (-not $sdk) { $sdk = Resolve-SdkDir (Join-Path $PSScriptRoot "external\aviutl2_sdk") }

if (-not $sdk) {
    Write-Host "aviutl2_sdk was not found locally. Fetching the SDK mirror from GitHub..."
    $sdkDir = Join-Path $PSScriptRoot "external\aviutl2_sdk"
    if (-not (Test-Path (Join-Path $sdkDir ".git"))) {
        New-Item -ItemType Directory -Path $sdkDir -Force | Out-Null
        git -C $sdkDir init -q
        git -C $sdkDir remote add origin https://github.com/aviutl2/aviutl2_sdk_mirror.git
    }
    git -C $sdkDir fetch -q --depth 1 origin $SdkCommit
    if ($LASTEXITCODE -ne 0) { throw "Failed to fetch aviutl2_sdk commit $SdkCommit." }
    git -C $sdkDir checkout -q FETCH_HEAD
    if ($LASTEXITCODE -ne 0) { throw "Failed to check out aviutl2_sdk commit $SdkCommit." }
    $sdk = Resolve-SdkDir $sdkDir
}

if (-not $sdk) {
    throw "aviutl2_sdk (filter2.h / module2.h) was not found. Specify -SdkPath <path_to_sdk> or set the AVIUTL2_SDK environment variable."
}
Write-Host "Using SDK: $sdk"

# 2. Detect vcvarsall.bat via vswhere
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vcvars = $null
if (Test-Path $vswhere) {
    $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vsPath) {
        $candidate = Join-Path $vsPath "VC\Auxiliary\Build\vcvarsall.bat"
        if (Test-Path $candidate) { $vcvars = $candidate }
    }
}
if (-not $vcvars) {
    throw "Visual Studio / MSVC environment (vcvarsall.bat) was not found. Install Visual Studio or Build Tools with the C++ workload."
}
Write-Host "Using VC environment: $vcvars"

# 3. Build BoundingBox.mod2
$source = Join-Path $PSScriptRoot "BoundingBox.cpp"
$output = Join-Path $PSScriptRoot "BoundingBox.mod2"
$build = Join-Path $env:TEMP ("BoundingBoxBuild-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $build -Force | Out-Null

try {
    $obj = Join-Path $build "BoundingBox.obj"
    $mod = Join-Path $build "BoundingBox.mod2"
    $lib = Join-Path $build "BoundingBox.lib"
    $cmd = "`"$vcvars`" x64 && cl.exe /nologo /O2 /std:c++17 /utf-8 /EHsc /LD /MT /W4 /permissive- `"/I$sdk`" `"/Fo$obj`" `"$source`" /link `"/OUT:$mod`" `"/IMPLIB:$lib`""
    cmd.exe /c $cmd
    if ($LASTEXITCODE -ne 0) {
        throw "BoundingBox.mod2 build failed with exit code $LASTEXITCODE."
    }
    if (-not (Test-Path $mod) -or (Get-Item $mod).Length -eq 0) {
        throw "BoundingBox.mod2 was not produced."
    }
    Copy-Item -LiteralPath $mod -Destination $output -Force
    Write-Host "Successfully built and copied to $output"
}
finally {
    Remove-Item -LiteralPath $build -Recurse -Force -ErrorAction SilentlyContinue
}

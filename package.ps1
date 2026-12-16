$ErrorActionPreference = "Stop"

if (-not $PSScriptRoot) {
    throw "Run this script as a file (.\package.ps1), not as an interactive command."
}

$distDir = Join-Path $PSScriptRoot "dist"
$zipPath = Join-Path $distDir "BoundingBox.zip"

# Rebuild BoundingBox.mod2 when it is missing or older than the source
$mod2 = Join-Path $PSScriptRoot "BoundingBox.mod2"
$cpp = Join-Path $PSScriptRoot "BoundingBox.cpp"
$needBuild = $false
if (-not (Test-Path $mod2)) {
    $needBuild = $true
} elseif ((Get-Item $cpp).LastWriteTimeUtc -gt (Get-Item $mod2).LastWriteTimeUtc) {
    $needBuild = $true
}
if ($needBuild) {
    Write-Host "BoundingBox.mod2 is missing or older than BoundingBox.cpp. Building first..."
    & (Join-Path $PSScriptRoot "build-BoundingBox.ps1")
}

# Distribution zip contents (exactly these four files, at the zip root)
$names = @(
    "BoundingBox.anm2",
    "BoundingBox.mod2",
    "LICENSE",
    "README.md"
)
$files = foreach ($name in $names) {
    $path = Join-Path $PSScriptRoot $name
    if (-not (Test-Path $path)) { throw "Required file not found: $name" }
    $path
}

if (Test-Path $distDir) {
    Remove-Item -LiteralPath $distDir -Recurse -Force
}
New-Item -ItemType Directory -Path $distDir -Force | Out-Null

Compress-Archive -Path $files -DestinationPath $zipPath -Force

# Verify the zip entries match the expected set and order
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $entries = @($zip.Entries | ForEach-Object { $_.FullName })
} finally {
    $zip.Dispose()
}
if (($entries -join "`n") -ne ($names -join "`n")) {
    throw "Zip contents do not match the expected files. Found: $($entries -join ', ')"
}

$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
Write-Host "Created distribution package: $zipPath"
Write-Host "SHA256: $hash"
Write-Host "Contents:"
$entries | ForEach-Object { Write-Host "  $_" }

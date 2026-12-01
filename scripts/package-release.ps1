param(
    [Parameter(Mandatory = $true)]
    [string]$OutputRoot,

    [Parameter(Mandatory = $true)]
    [string]$Version,

    [Parameter(Mandatory = $true)]
    [ValidateSet("stable", "preview")]
    [string]$Channel
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$repoRoot = Split-Path -Parent $PSScriptRoot
$packageName = "RuVoyah_{0}_{1}" -f $Version, $Channel
$packageRoot = Join-Path $OutputRoot $packageName
$overlayRoot = Join-Path $packageRoot "overlay apk"
$archivePath = Join-Path $OutputRoot ($packageName + ".zip")

. (Join-Path $PSScriptRoot "translation-tools.ps1")
$apkFiles = @(
    foreach ($app in (Get-TranslationApps)) {
        (Get-OverlayBuildContext -RepoRoot $repoRoot -App $app).ApkPath
    }
)

$rootFiles = @(
    "adb",
    "adb.exe",
    "AdbWinApi.dll",
    "AdbWinUsbApi.dll",
    "install_win.bat",
    "install_mac.sh",
    "uninstall_win.bat",
    "uninstall_mac.sh",
    "disable-verity_win.bat",
    "disable-verity_mac.sh",
    "license.txt",
    "overlay-packages.txt",
    "docs/firmware-7.3.1-audit.md"
)

if (Test-Path $packageRoot) {
    Remove-Item -LiteralPath $packageRoot -Recurse -Force
}

if (Test-Path $archivePath) {
    Remove-Item -LiteralPath $archivePath -Force
}

New-Item -ItemType Directory -Path $packageRoot -Force | Out-Null
New-Item -ItemType Directory -Path $overlayRoot -Force | Out-Null

foreach ($file in $rootFiles) {
    Copy-Item -LiteralPath (Join-Path $repoRoot $file) -Destination $packageRoot -Force
}

foreach ($apkPath in $apkFiles) {
    if (-not (Test-Path $apkPath)) {
        throw "Missing built APK: $apkPath"
    }

    Copy-Item -LiteralPath $apkPath -Destination $overlayRoot -Force
}

$readmeText = @"
RuVoyah package: $Channel
Version: $Version

Coverage is partial. Read firmware-7.3.1-audit.md before installation.
A successful build does not verify overlay activation or layout on a vehicle.

1. Connect the vehicle over adb.
2. Run install_win.bat on Windows or install_mac.sh on macOS.
3. The install script performs verity preparation automatically when needed.
4. To remove overlays, run uninstall_win.bat or uninstall_mac.sh.
"@

Set-Content -LiteralPath (Join-Path $packageRoot "README.txt") -Value $readmeText -Encoding UTF8
Set-Content -LiteralPath (Join-Path $packageRoot "version.txt") -Value $Version -Encoding UTF8

Compress-Archive -Path (Join-Path $packageRoot "*") -DestinationPath $archivePath -Force

Write-Host "Created package: $archivePath"

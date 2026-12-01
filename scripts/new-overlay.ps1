param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z][a-z0-9]*$')]
    [string]$App,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$')]
    [string]$TargetPackage
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
$templateRoot = Join-Path $repoRoot "source code/ruvoyahoverlaysentry"
$projectRoot = Join-Path $repoRoot "source code/ruvoyahoverlay$App"
if (Test-Path -LiteralPath $projectRoot) { throw "Project already exists: $projectRoot" }
if (-not (Test-Path -LiteralPath (Join-Path $repoRoot "translations/$App/strings.xml"))) {
    throw "Add canonical translations/$App/strings.xml first."
}

# Generate code-free scaffolding only. Never copy stock APKs or generated res/.
$files = @(
    "settings.gradle",
    "build.gradle",
    "gradle.properties",
    "gradlew.bat",
    "gradlew",
    "app/build.gradle",
    "app/src/main/AndroidManifest.xml"
)
$utf8 = [System.Text.UTF8Encoding]::new($false)
foreach ($file in $files) {
    $text = [System.IO.File]::ReadAllText((Join-Path $templateRoot $file))
    $text = $text.Replace("ru.voyah.overlay.sentry", "ru.voyah.overlay.$App")
    $text = $text.Replace("com.arcsoft.sentryService", $TargetPackage)
    $destination = Join-Path $projectRoot $file
    New-Item -ItemType Directory -Force (Split-Path -Parent $destination) | Out-Null
    [System.IO.File]::WriteAllText($destination, $text, $utf8)
}
Write-Host "Created $projectRoot"
Write-Host "Add ru.voyah.overlay.$App to overlay-packages.txt; builds and installers use this registry."

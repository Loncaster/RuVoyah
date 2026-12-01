param(
    [Parameter(Mandatory = $true)]
    [string]$DecodedRoot,

    [Parameter(Mandatory = $true)]
    [string]$OutputPath
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

# Read-only audit of apktool output. Original APKs and decoded resources stay
# outside the repository. Key presence is not proof of on-car UI coverage.
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "translation-tools.ps1")
$androidNamespace = "http://schemas.android.com/apk/res/android"
$byPackage = @{}
foreach ($app in (Get-TranslationApps)) {
    $context = Get-OverlayBuildContext -RepoRoot $repoRoot -App $app
    [xml]$manifest = Get-Content -LiteralPath (Join-Path $context.ProjectRoot "app/src/main/AndroidManifest.xml") -Raw -Encoding UTF8
    $target = $manifest.DocumentElement.SelectSingleNode("overlay").GetAttribute("targetPackage", $androidNamespace)
    if ($byPackage.ContainsKey($target)) {
        throw "Duplicate overlay target: $target"
    }
    $byPackage[$target] = $app
}

$report = @(
    foreach ($directory in (Get-ChildItem -LiteralPath $DecodedRoot -Directory | Sort-Object Name)) {
        $manifestPath = Join-Path $directory.FullName "AndroidManifest.xml"
        $resPath = Join-Path $directory.FullName "res"
        if (-not (Test-Path -LiteralPath $manifestPath)) {
            continue
        }

        [xml]$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8
        $package = $manifest.DocumentElement.GetAttribute("package")
        $app = $byPackage[$package]
        $canonical = @{}
        if ($app) {
            foreach ($filename in @("imported.xml", "strings.xml", "kept-original.xml")) {
                $translationPath = Join-Path $repoRoot "translations/$app/$filename"
                if (-not (Test-Path -LiteralPath $translationPath)) { continue }
                [xml]$translations = Get-Content -LiteralPath $translationPath -Raw -Encoding UTF8
                $fileKeys = @{}
                foreach ($node in $translations.SelectNodes("/resources/*[@name]")) {
                    $type = if ($node.LocalName -eq "string-array") { "array" } else { $node.LocalName }
                    $key = "$type/$($node.GetAttribute('name'))"
                    if ($fileKeys.ContainsKey($key)) { throw "Duplicate translation: $app $filename $key" }
                    $fileKeys[$key] = $true
                    $canonical[$key] = $node
                }
            }
        }

        $resources = @{}
        $variants = 0
        $valuesDirectories = @()
        if (Test-Path -LiteralPath $resPath) {
            $valuesDirectories = @(Get-ChildItem -LiteralPath $resPath -Directory | Where-Object { $_.Name -match '^values($|-)' } | Sort-Object Name)
        }
        foreach ($values in $valuesDirectories) {
            foreach ($file in (Get-ChildItem -LiteralPath $values.FullName -Filter *.xml -File)) {
                [xml]$xml = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
                foreach ($node in $xml.SelectNodes("/resources/string | /resources/string-array | /resources/plurals")) {
                    $type = if ($node.LocalName -eq "string-array") { "array" } else { $node.LocalName }
                    $key = "$type/$($node.GetAttribute('name'))"
                    $variants++
                    if (-not $resources.ContainsKey($key)) {
                        $resources[$key] = [pscustomobject]@{
                            Resource = $key
                            HasCjk = $false
                            Configurations = [System.Collections.Generic.List[string]]::new()
                        }
                    }
                    $resources[$key].Configurations.Add($values.Name)
                    if ($node.InnerText -match '[\u3400-\u9FFF]') { $resources[$key].HasCjk = $true }
                }
            }
        }

        $missing = @(
            foreach ($key in ($resources.Keys | Sort-Object)) {
                if (-not $canonical.ContainsKey($key)) { $resources[$key] }
            }
        )
        $stale = @($canonical.Keys | Where-Object { -not $resources.ContainsKey($_) } | Sort-Object)
        $matched = @($canonical.Keys | Where-Object { $resources.ContainsKey($_) })
        [pscustomobject]@{
            Apk = $directory.Name
            Package = $package
            App = $app
            ResourceKeys = $resources.Count
            ResourceVariants = $variants
            CanonicalKeys = $canonical.Count
            MatchingKeys = $matched.Count
            MissingKeys = $missing.Count
            MissingCjkKeys = @($missing | Where-Object HasCjk).Count
            StaleKeys = $stale
            Missing = $missing
        }
    }
)

if ($report.Count -eq 0) { throw "No decoded applications found in $DecodedRoot" }
$outputFullPath = [System.IO.Path]::GetFullPath($OutputPath)
$repoFullPath = [System.IO.Path]::GetFullPath($repoRoot).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
if ($outputFullPath.StartsWith($repoFullPath, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Save firmware audit reports outside the repository."
}
$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outputFullPath -Encoding UTF8
$report | Select-Object Apk, App, MatchingKeys, MissingKeys, MissingCjkKeys | Format-Table -AutoSize
Write-Host "Audit saved: $outputFullPath"

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

function Get-TranslationProjectMap {
    $map = [ordered]@{}
    $registryPath = Join-Path (Split-Path -Parent $PSScriptRoot) "overlay-packages.txt"
    foreach ($package in (Get-Content -LiteralPath $registryPath -Encoding UTF8)) {
        if ([string]::IsNullOrWhiteSpace($package)) { continue }
        if ($package -cnotmatch '^ru\.voyah\.overlay\.([a-z][a-z0-9]*)$') {
            throw "Invalid overlay package in registry: $package"
        }
        $app = $Matches[1]
        if ($map.Contains($app)) { throw "Duplicate overlay in registry: $app" }
        $map[$app] = "ruvoyahoverlay$app"
    }
    if ($map.Count -eq 0) { throw "Empty overlay package registry" }
    return $map
}

function Get-TranslationProject {
    param(
        [Parameter(Mandatory = $true)]
        [string]$App
    )

    $map = Get-TranslationProjectMap
    if (-not $map.Contains($App)) {
        $allowed = ($map.Keys -join ", ")
        throw "Unknown app '$App'. Allowed values: $allowed"
    }

    return [string]$map[$App]
}

function Get-TranslationApps {
    return [string[]](Get-TranslationProjectMap).Keys
}

function Get-OverlayBuildContext {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$App
    )

    $project = Get-TranslationProject -App $App
    $projectRoot = Join-Path $RepoRoot "source code/$project"
    $apkPath = Join-Path $projectRoot "app/build/outputs/apk/debug/ru.voyah.overlay.$App.apk"

    return [pscustomobject]@{
        App = $App
        Project = $project
        ProjectRoot = $projectRoot
        ApkPath = $apkPath
    }
}

function Merge-StockSpeechResources {
    param([xml]$Document, [string]$Path, [string[]]$Prefixes, [string]$App)
    [xml]$speech = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $speechKeys = @{}
    foreach ($node in $speech.SelectNodes('/resources/*[@name]')) {
        $name = $node.GetAttribute('name')
        $allowed = @($Prefixes | Where-Object { $name.StartsWith($_, [System.StringComparison]::Ordinal) }).Count -gt 0
        if ($node.LocalName -ne 'string' -or -not $allowed -or $speechKeys.ContainsKey($name) -or
            $node.InnerText.StartsWith('@') -or $node.InnerText.StartsWith('?')) {
            throw "Invalid stock speech resource: $App $name"
        }
        $speechKeys[$name] = $true
        $existing = @($Document.SelectNodes('/resources/string') | Where-Object { $_.GetAttribute('name') -eq $name })
        foreach ($old in $existing) { $null = $Document.DocumentElement.RemoveChild($old) }
        $null = $Document.DocumentElement.AppendChild($Document.ImportNode($node, $true))
    }
}

function Sync-TranslationResources {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [string]$App
    )

    $apps = if ($PSBoundParameters.ContainsKey("App")) {
        @($App)
    }
    else {
        Get-TranslationApps
    }

    foreach ($currentApp in $apps) {
        $context = Get-OverlayBuildContext -RepoRoot $RepoRoot -App $currentApp
        $sourcePath = Join-Path $RepoRoot "translations/$currentApp/strings.xml"
        if (-not (Test-Path -LiteralPath $sourcePath)) {
            throw "Missing canonical translation file: $sourcePath"
        }

        $resourceRoot = Join-Path $context.ProjectRoot "app/src/main/res"
        # Imported resources are generated from exact, validated resource matches.
        # Manual entries override imports. The explicit stock-speech safety layer
        # below is the only exception, until Russian TTS has been verified.
        [xml]$merged = Get-Content -LiteralPath $sourcePath -Raw -Encoding UTF8
        $keys = @{}
        foreach ($node in $merged.SelectNodes('/resources/*[@name]')) {
            $key = "$($node.LocalName)/$($node.GetAttribute('name'))"
            if ($keys.ContainsKey($key)) { throw "Duplicate canonical resource: $currentApp $key" }
            $keys[$key] = $true
        }
        $importPath = Join-Path $RepoRoot "translations/$currentApp/imported.xml"
        if (Test-Path -LiteralPath $importPath) {
            [xml]$imported = Get-Content -LiteralPath $importPath -Raw -Encoding UTF8
            $importKeys = @{}
            foreach ($node in $imported.SelectNodes('/resources/*[@name]')) {
                $key = "$($node.LocalName)/$($node.GetAttribute('name'))"
                if ($importKeys.ContainsKey($key)) { throw "Duplicate imported resource: $currentApp $key" }
                $importKeys[$key] = $true
                if (-not $keys.ContainsKey($key)) {
                    $null = $merged.DocumentElement.AppendChild($merged.ImportNode($node, $true))
                    $keys[$key] = $true
                }
            }
        }
        $speechPath = Join-Path $RepoRoot "translations/$currentApp/kept-original.xml"
        $speechPrefixes = @()
        if (Test-Path -LiteralPath $speechPath) {
            $policyPath = Join-Path $RepoRoot 'translations/stock-speech-policy.json'
            if (-not (Test-Path -LiteralPath $policyPath)) { throw "Missing stock speech policy: $currentApp" }
            $policies = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $property = $policies.PSObject.Properties[$currentApp]
            if ($null -eq $property) { throw "Missing stock speech policy entry: $currentApp" }
            $speechPrefixes = @($property.Value)
            Merge-StockSpeechResources -Document $merged -Path $speechPath -Prefixes $speechPrefixes -App $currentApp
        }
        foreach ($folder in @("values", "values-en", "values-zh", "values-zh-rCN")) {
            $folderDocument = $merged.Clone()
            $hasLocaleSpeech = $false
            if ($folder -ne 'values') {
                $localePath = Join-Path $RepoRoot "translations/$currentApp/kept-original-$($folder.Substring(7)).xml"
                $hasLocaleSpeech = Test-Path -LiteralPath $localePath
                if ($hasLocaleSpeech) {
                    if ($speechPrefixes.Count -eq 0) { throw "Missing base stock speech policy: $currentApp" }
                    Merge-StockSpeechResources -Document $folderDocument -Path $localePath -Prefixes $speechPrefixes -App $currentApp
                }
            }
            $destinationDir = Join-Path $resourceRoot $folder
            New-Item -ItemType Directory -Path $destinationDir -Force | Out-Null

            $destination = Join-Path $destinationDir "strings.xml"
            if (-not (Test-Path -LiteralPath $importPath) -and -not (Test-Path -LiteralPath $speechPath) -and -not $hasLocaleSpeech) {
                Copy-Item -LiteralPath $sourcePath -Destination $destination -Force
            }
            else {
                $settings = [System.Xml.XmlWriterSettings]::new()
                $settings.Indent = $true
                $settings.Encoding = [System.Text.UTF8Encoding]::new($false)
                $writer = [System.Xml.XmlWriter]::Create($destination, $settings)
                try { $folderDocument.Save($writer) } finally { $writer.Dispose() }
            }
        }
    }
}

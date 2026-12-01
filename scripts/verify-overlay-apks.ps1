param(
    [Parameter(Mandatory = $true)]
    [string]$Aapt2Path,

    [Parameter(Mandatory = $true)]
    [string]$ApkSignerPath,

    [string]$ReportPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'translation-tools.ps1')
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-DexString {
    param([byte[]]$Data, [uint32]$Index)
    if ($Index -ge [BitConverter]::ToUInt32($Data, 56)) { throw 'Invalid DEX string index' }
    $table = [BitConverter]::ToUInt32($Data, 60)
    $position = [BitConverter]::ToUInt32($Data, $table + 4 * $Index)
    while (($Data[$position] -band 128) -ne 0) { $position++ }
    $position++
    $end = $position
    while ($end -lt $Data.Length -and $Data[$end] -ne 0) { $end++ }
    if ($end -ge $Data.Length) { throw 'Invalid DEX string data' }
    return [Text.Encoding]::UTF8.GetString($Data, $position, $end - $position)
}

function Get-DexType {
    param([byte[]]$Data, [uint32]$Index)
    if ($Index -ge [BitConverter]::ToUInt32($Data, 64)) { throw 'Invalid DEX type index' }
    $table = [BitConverter]::ToUInt32($Data, 68)
    return Get-DexString -Data $Data -Index ([BitConverter]::ToUInt32($Data, $table + 4 * $Index))
}

function Test-GeneratedResourceDex {
    param([byte[]]$Data, [string]$Package)
    # AGP packages generated R classes even with hasCode=false. They are resource
    # metadata, not application code. Permit only that narrow, expected payload.
    if ($Data.Length -lt 112 -or [Text.Encoding]::ASCII.GetString($Data, 0, 8) -notmatch "^dex`n0[0-9]{2}`0$") {
        throw 'Invalid DEX header'
    }
    $resourceType = '^L' + [regex]::Escape($Package.Replace('.', '/')) + '/R(?:\$[A-Za-z0-9_]+)?;$'
    $count = [BitConverter]::ToUInt32($Data, 96)
    $offset = [BitConverter]::ToUInt32($Data, 100)
    for ($i = 0; $i -lt $count; $i++) {
        $type = Get-DexType -Data $Data -Index ([BitConverter]::ToUInt32($Data, $offset + 32 * $i))
        if ($type -notmatch $resourceType) { throw "Application class found: $type" }
    }
    $fields = [BitConverter]::ToUInt32($Data, 80)
    $fieldOffset = [BitConverter]::ToUInt32($Data, 84)
    for ($i = 0; $i -lt $fields; $i++) {
        $position = $fieldOffset + 8 * $i
        $owner = Get-DexType -Data $Data -Index ([BitConverter]::ToUInt16($Data, $position))
        $type = Get-DexType -Data $Data -Index ([BitConverter]::ToUInt16($Data, $position + 2))
        if ($owner -notmatch $resourceType -or $type -notin @('I', '[I')) {
            throw "Unexpected resource field: $owner $type"
        }
    }
    $methods = [BitConverter]::ToUInt32($Data, 88)
    $methodOffset = [BitConverter]::ToUInt32($Data, 92)
    for ($i = 0; $i -lt $methods; $i++) {
        $position = $methodOffset + 8 * $i
        $owner = Get-DexType -Data $Data -Index ([BitConverter]::ToUInt16($Data, $position))
        $name = Get-DexString -Data $Data -Index ([BitConverter]::ToUInt32($Data, $position + 4))
        $resourceInitializer = $owner -match $resourceType -and $name -in @('<init>', '<clinit>')
        $objectConstructor = $owner -eq 'Ljava/lang/Object;' -and $name -eq '<init>'
        if (-not $resourceInitializer -and -not $objectConstructor) { throw "Application method found: $owner $name" }
        $prototype = [BitConverter]::ToUInt16($Data, $position + 2)
        if ($prototype -ge [BitConverter]::ToUInt32($Data, 72)) { throw 'Invalid DEX prototype' }
        $prototypeOffset = [BitConverter]::ToUInt32($Data, 76) + 12 * $prototype
        $returns = Get-DexType -Data $Data -Index ([BitConverter]::ToUInt32($Data, $prototypeOffset + 4))
        $arguments = [BitConverter]::ToUInt32($Data, $prototypeOffset + 8)
        if ($returns -ne 'V' -or ($arguments -ne 0 -and [BitConverter]::ToUInt32($Data, $arguments) -ne 0)) {
            throw "Unexpected resource initializer signature: $owner $name"
        }
    }
    return $count
}

foreach ($tool in @($Aapt2Path, $ApkSignerPath)) {
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) { throw "Missing verification tool: $tool" }
}

$android = 'http://schemas.android.com/apk/res/android'
$report = @(
    foreach ($app in (Get-TranslationApps)) {
        $context = Get-OverlayBuildContext -RepoRoot $repoRoot -App $app
        $apk = $context.ApkPath
        $package = "ru.voyah.overlay.$app"
        $resourceClasses = 0
        if (-not (Test-Path -LiteralPath $apk -PathType Leaf)) { throw "Missing built overlay: $app" }
        $zip = [System.IO.Compression.ZipFile]::OpenRead($apk)
        try {
            $entries = @($zip.Entries | ForEach-Object { $_.FullName })
            if ('AndroidManifest.xml' -notin $entries -or 'resources.arsc' -notin $entries) {
                throw "Not a resource overlay APK: $app"
            }
            if (@($entries | Where-Object { $_ -match '\.so$' -or $_.StartsWith('lib/') }).Count -gt 0) {
                throw "Native executable payload found in overlay: $app"
            }
            foreach ($entry in @($zip.Entries | Where-Object { $_.FullName -match '\.dex$' })) {
                $stream = $entry.Open()
                $buffer = [IO.MemoryStream]::new()
                try {
                    $stream.CopyTo($buffer)
                    $resourceClasses += Test-GeneratedResourceDex -Data $buffer.ToArray() -Package $package
                }
                finally { $stream.Dispose(); $buffer.Dispose() }
            }
        }
        finally { $zip.Dispose() }

        [xml]$source = Get-Content -LiteralPath (Join-Path $context.ProjectRoot 'app/src/main/AndroidManifest.xml') -Raw
        $target = $source.manifest.overlay.GetAttribute('targetPackage', $android)
        $dump = (& $Aapt2Path dump xmltree --file AndroidManifest.xml $apk 2>&1) -join "`n"
        if ($LASTEXITCODE -ne 0) { throw "Cannot inspect APK manifest: $app`n$dump" }
        if ($dump -notmatch ('(?m)^\s*A:\s+package="' + [regex]::Escape($package) + '"') -or
            $dump -notmatch ('android:targetPackage\([^)]*\)="' + [regex]::Escape($target) + '"') -or
            $dump -notmatch 'android:hasCode\([^)]*\)=false' -or
            $dump -match '(?m)^\s*E:\s+(activity(?:-alias)?|service|receiver|provider|uses-permission)(?:\s|$)') {
            throw "Unexpected package, target, code flag or component in APK: $app"
        }
        $signature = (& $ApkSignerPath verify $apk 2>&1) -join "`n"
        if ($LASTEXITCODE -ne 0) { throw "APK signature verification failed: $app`n$signature" }
        [pscustomobject]@{
            App = $app
            Package = $package
            TargetPackage = $target
            Sha256 = (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant()
            Bytes = (Get-Item -LiteralPath $apk).Length
            GeneratedResourceClasses = $resourceClasses
        }
    }
)
if ($ReportPath) {
    $report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
}
Write-Host "Verified $($report.Count) signed resource overlays: matching targets, hasCode=false, generated R classes only."

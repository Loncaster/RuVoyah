Describe 'firmware resource audit' {
    It 'counts regional strings, arrays and plurals without treating key presence as screen coverage' {
        $tempRoot = Join-Path $env:TEMP ('ruvoyah-audit-test-' + [guid]::NewGuid().ToString('N'))
        $decodedRoot = Join-Path $tempRoot 'decoded'
        $appRoot = Join-Path $decodedRoot 'SentryService'
        $outputPath = Join-Path $tempRoot 'audit.json'
        try {
            New-Item -ItemType Directory -Force (Join-Path $appRoot 'res/values') | Out-Null
            New-Item -ItemType Directory -Force (Join-Path $appRoot 'res/values-zh-rCN') | Out-Null
            Set-Content -LiteralPath (Join-Path $appRoot 'AndroidManifest.xml') -Encoding UTF8 -Value '<manifest package="com.arcsoft.sentryService" />'
            Set-Content -LiteralPath (Join-Path $appRoot 'res/values/strings.xml') -Encoding UTF8 -Value @'
<resources>
    <string name="cancel">Cancel</string>
    <string name="untranslated">Default text</string>
    <string-array name="choices"><item>First</item><item>Second</item></string-array>
    <plurals name="events"><item quantity="other">%d events</item></plurals>
</resources>
'@
            Set-Content -LiteralPath (Join-Path $appRoot 'res/values-zh-rCN/strings.xml') -Encoding UTF8 -Value @'
<resources>
    <string name="cancel">&#x53D6;&#x6D88;</string>
    <string name="untranslated">&#x6587;&#x672C;</string>
    <string name="regional_only">&#x4E2D;&#x6587;</string>
    <string-array name="choices"><item>&#x4E00;</item><item>&#x4E8C;</item></string-array>
</resources>
'@
            & "$PSScriptRoot/../audit-firmware.ps1" -DecodedRoot $decodedRoot -OutputPath $outputPath | Out-Null
            $report = @(Get-Content -LiteralPath $outputPath -Raw -Encoding UTF8 | ConvertFrom-Json)
            $report.Count | Should Be 1
            $report[0].App | Should Be 'sentry'
            $report[0].ResourceKeys | Should Be 5
            $report[0].ResourceVariants | Should Be 8
            $report[0].MatchingKeys | Should Be 1
            $report[0].MissingKeys | Should Be 4
            $report[0].MissingCjkKeys | Should Be 3
            @($report[0].Missing | Where-Object Resource -eq 'array/choices').Count | Should Be 1
            @($report[0].Missing | Where-Object Resource -eq 'plurals/events').Count | Should Be 1
            $report[0].StaleKeys | Should Contain 'string/function_exit'
        }
        finally {
            if (Test-Path -LiteralPath $tempRoot) {
                Remove-Item -LiteralPath $tempRoot -Recurse -Force
            }
        }
    }

    It 'includes decoded APKs with no res directory as zero-resource packages' {
        $tempRoot = Join-Path $env:TEMP ('ruvoyah-audit-empty-' + [guid]::NewGuid().ToString('N'))
        $decodedRoot = Join-Path $tempRoot 'decoded'
        $appRoot = Join-Path $decodedRoot 'EmptyService'
        $outputPath = Join-Path $tempRoot 'audit.json'
        try {
            New-Item -ItemType Directory -Force $appRoot | Out-Null
            Set-Content -LiteralPath (Join-Path $appRoot 'AndroidManifest.xml') -Encoding UTF8 -Value '<manifest package="com.example.emptyservice" />'
            & "$PSScriptRoot/../audit-firmware.ps1" -DecodedRoot $decodedRoot -OutputPath $outputPath | Out-Null
            $report = Get-Content -LiteralPath $outputPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $report.Package | Should Be 'com.example.emptyservice'
            $report.ResourceKeys | Should Be 0
            $report.MissingKeys | Should Be 0
        }
        finally {
            if (Test-Path -LiteralPath $tempRoot) {
                Remove-Item -LiteralPath $tempRoot -Recurse -Force
            }
        }
    }

    It 'rejects a missing decoded directory instead of returning a successful empty audit' {
        $tempRoot = Join-Path $env:TEMP ('ruvoyah-audit-missing-' + [guid]::NewGuid().ToString('N'))
        {
            & "$PSScriptRoot/../audit-firmware.ps1" -DecodedRoot $tempRoot -OutputPath (Join-Path $env:TEMP 'unused-audit.json')
        } | Should Throw
    }
}

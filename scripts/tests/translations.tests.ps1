Describe 'translation tools' {
    It 'returns the user-facing app to overlay mapping' {
        . "$PSScriptRoot/../translation-tools.ps1"

        $map = Get-TranslationProjectMap

        $map.Keys | Should Be @(
            'setting',
            'launcher',
            'vehicle',
            'vehiclesetting',
            'hiboard',
            'bluetoothphone',
            'dvr',
            'sentry',
            'factorytest',
            'parking',
            'systemui',
            'systempolicy',
            'systemservice',
            'powermanager',
            'camera',
            'roa',
            'instrumentcard',
            'island',
            'campmode',
            'restmode',
            'settingnetwork',
            'remotedebug',
            'smartscene',
            'nowui',
            'calendar',
            'messagecenter',
            'thirdscreen',
            'gallery',
            'video',
            'music',
            'radio',
            'login',
            'voiceclone',
            'qgime',
            'qgimesecond',
            'ipkupdate',
            'ota',
            'quickapp',
            'developeroptions',
            'ivoka',
            'ivoka1',
            'androidbluetooth',
            'navigation',
            'qgmedia',
            'qingplay',
            'calendarsync',
            'clouddesk',
            'wecarflow',
            'carsignal',
            'activityresolver',
            'captiveportal',
            'soundpicker',
            'carsettings'
        )
        $map['setting'] | Should Be 'ruvoyahoverlaysetting'
        $map['vehiclesetting'] | Should Be 'ruvoyahoverlayvehiclesetting'
    }

    It 'copies a canonical strings.xml into all supported destination folders' {
        . "$PSScriptRoot/../translation-tools.ps1"

        $tempRoot = Join-Path $env:TEMP ('ruvoyah-sync-test-' + [guid]::NewGuid().ToString('N'))
        $repoRoot = Join-Path $tempRoot 'repo'
        $translationsDir = Join-Path $repoRoot 'translations/setting'
        $overlayDir = Join-Path $repoRoot 'source code/ruvoyahoverlaysetting/app/src/main/res'

        try {
            New-Item -ItemType Directory -Force $translationsDir | Out-Null
            foreach ($folder in @('values', 'values-en', 'values-zh', 'values-zh-rCN')) {
                New-Item -ItemType Directory -Force (Join-Path $overlayDir $folder) | Out-Null
            }

            $content = @'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">Настройки</string>
</resources>
'@
            $sourcePath = Join-Path $translationsDir 'strings.xml'
            Set-Content -LiteralPath $sourcePath -Value $content -Encoding UTF8

            Sync-TranslationResources -RepoRoot $repoRoot -App 'setting'

            $expected = Get-Content -Raw $sourcePath
            foreach ($folder in @('values', 'values-en', 'values-zh', 'values-zh-rCN')) {
                $target = Join-Path $overlayDir "$folder/strings.xml"
                (Get-Content -Raw $target) | Should Be $expected
            }
        }
        finally {
            if (Test-Path $tempRoot) {
                Remove-Item -LiteralPath $tempRoot -Recurse -Force
            }
        }
    }

    It 'merges imported labels, arrays and plurals while keeping manual translations authoritative' {
        . "$PSScriptRoot/../translation-tools.ps1"
        $tempRoot = Join-Path $env:TEMP ('ruvoyah-import-test-' + [guid]::NewGuid().ToString('N'))
        $repoRoot = Join-Path $tempRoot 'repo'
        $translationsDir = Join-Path $repoRoot 'translations/setting'
        try {
            New-Item -ItemType Directory -Force $translationsDir | Out-Null
            Set-Content -LiteralPath (Join-Path $translationsDir 'strings.xml') -Encoding UTF8 -Value '<resources><string name="app_name">Manual name</string></resources>'
            Set-Content -LiteralPath (Join-Path $translationsDir 'imported.xml') -Encoding UTF8 -Value @'
<resources>
    <string name="app_name">Imported name</string>
    <string name="hint" formatted="false">100%</string>
    <string-array name="choices"><item>First</item><item>Second</item></string-array>
    <plurals name="events"><item quantity="one">%d event</item><item quantity="other">%d events</item></plurals>
</resources>
'@
            Sync-TranslationResources -RepoRoot $repoRoot -App setting
            foreach ($folder in @('values', 'values-en', 'values-zh', 'values-zh-rCN')) {
                [xml]$result = Get-Content -LiteralPath (Join-Path $repoRoot "source code/ruvoyahoverlaysetting/app/src/main/res/$folder/strings.xml") -Raw -Encoding UTF8
                $result.SelectSingleNode('/resources/string[@name="app_name"]').InnerText | Should Be 'Manual name'
                $result.SelectSingleNode('/resources/string[@name="hint"]').GetAttribute('formatted') | Should Be 'false'
                $result.SelectNodes('/resources/string-array[@name="choices"]/item').Count | Should Be 2
                $result.SelectNodes('/resources/plurals[@name="events"]/item').Count | Should Be 2
            }
            (Get-Content -LiteralPath (Join-Path $translationsDir 'strings.xml') -Raw) | Should Not Match 'Imported name'
        }
        finally {
            if (Test-Path $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
        }
    }

    It 'creates missing destination folders before copying translations' {
        . "$PSScriptRoot/../translation-tools.ps1"

        $tempRoot = Join-Path $env:TEMP ('ruvoyah-sync-missing-dir-test-' + [guid]::NewGuid().ToString('N'))
        $repoRoot = Join-Path $tempRoot 'repo'
        $translationsDir = Join-Path $repoRoot 'translations/setting'
        $resourceRoot = Join-Path $repoRoot 'source code/ruvoyahoverlaysetting/app/src/main/res'

        try {
            New-Item -ItemType Directory -Force $translationsDir | Out-Null
            New-Item -ItemType Directory -Force $resourceRoot | Out-Null

            $content = @'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">Настройки</string>
</resources>
'@
            Set-Content -LiteralPath (Join-Path $translationsDir 'strings.xml') -Value $content -Encoding UTF8

            Sync-TranslationResources -RepoRoot $repoRoot -App 'setting'

            foreach ($folder in @('values', 'values-en', 'values-zh', 'values-zh-rCN')) {
                $target = Join-Path $resourceRoot "$folder/strings.xml"
                Test-Path -LiteralPath $target | Should Be $true
            }
        }
        finally {
            if (Test-Path $tempRoot) {
                Remove-Item -LiteralPath $tempRoot -Recurse -Force
            }
        }
    }

    It 'resolves every expected user-facing app name' {
        . "$PSScriptRoot/../translation-tools.ps1"

        foreach ($app in (Get-TranslationApps)) {
            { Get-TranslationProject -App $app } | Should Not Throw
        }
    }

    It 'preserves stock speech independently of translated screen labels' {
        . "$PSScriptRoot/../translation-tools.ps1"
        $tempRoot = Join-Path $env:TEMP ('ruvoyah-speech-test-' + [guid]::NewGuid().ToString('N'))
        $repoRoot = Join-Path $tempRoot 'repo'
        $directory = Join-Path $repoRoot 'translations/setting'
        try {
            New-Item -ItemType Directory -Force $directory | Out-Null
            Set-Content -LiteralPath (Join-Path $repoRoot 'translations/stock-speech-policy.json') -Encoding UTF8 -Value '{"setting":["tts_"]}'
            Set-Content -LiteralPath (Join-Path $directory 'strings.xml') -Encoding UTF8 -Value '<resources><string name="screen_warning">Экран</string><string name="tts_warning">@string/screen_warning</string></resources>'
            Set-Content -LiteralPath (Join-Path $directory 'kept-original.xml') -Encoding UTF8 -Value '<resources><string name="tts_warning">原文</string></resources>'
            Set-Content -LiteralPath (Join-Path $directory 'kept-original-en.xml') -Encoding UTF8 -Value '<resources><string name="tts_warning">Original English</string></resources>'
            Sync-TranslationResources -RepoRoot $repoRoot -App setting
            [xml]$result = Get-Content -LiteralPath (Join-Path $repoRoot 'source code/ruvoyahoverlaysetting/app/src/main/res/values/strings.xml') -Raw -Encoding UTF8
            $result.SelectSingleNode('/resources/string[@name="screen_warning"]').InnerText | Should Be 'Экран'
            $result.SelectSingleNode('/resources/string[@name="tts_warning"]').InnerText | Should Be '原文'
            [xml]$english = Get-Content -LiteralPath (Join-Path $repoRoot 'source code/ruvoyahoverlaysetting/app/src/main/res/values-en/strings.xml') -Raw -Encoding UTF8
            $english.SelectSingleNode('/resources/string[@name="screen_warning"]').InnerText | Should Be 'Экран'
            $english.SelectSingleNode('/resources/string[@name="tts_warning"]').InnerText | Should Be 'Original English'
            Set-Content -LiteralPath (Join-Path $directory 'kept-original.xml') -Encoding UTF8 -Value '<resources><string name="screen_warning">Запрещено</string></resources>'
            { Sync-TranslationResources -RepoRoot $repoRoot -App setting } | Should Throw
            Set-Content -LiteralPath (Join-Path $directory 'kept-original.xml') -Encoding UTF8 -Value '<resources><string name="tts_warning">@string/screen_warning</string></resources>'
            { Sync-TranslationResources -RepoRoot $repoRoot -App setting } | Should Throw
        }
        finally {
            if (Test-Path $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
        }
    }

    It 'keeps added overlays code-free and limited to text resources' {
        . "$PSScriptRoot/../translation-tools.ps1"
        $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $originalApps = @('setting', 'launcher', 'vehicle', 'vehiclesetting', 'hiboard', 'bluetoothphone', 'dvr')
        $android = 'http://schemas.android.com/apk/res/android'
        foreach ($app in (Get-TranslationApps | Where-Object { $_ -notin $originalApps })) {
            $main = Join-Path $repoRoot "source code/ruvoyahoverlay$app/app/src/main"
            [xml]$manifest = Get-Content -LiteralPath (Join-Path $main 'AndroidManifest.xml') -Raw
            $manifest.manifest.application.GetAttribute('hasCode', $android) | Should Be 'false'
            $manifest.SelectNodes('//activity|//service|//receiver|//provider|//uses-permission').Count | Should Be 0
            @(Get-ChildItem -LiteralPath $main -Recurse -File |
                Where-Object { $_.Extension -in @('.java', '.kt', '.dex', '.so') }).Count | Should Be 0
            foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $repoRoot "translations/$app") -Filter '*.xml')) {
                [xml]$document = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
                foreach ($node in $document.resources.ChildNodes) {
                    if ($node.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
                    $node.LocalName | Should Match '^(string|string-array|plurals)$'
                }
            }
        }
        (Get-TranslationApps) | Should Not Contain 'carconnect'
        (Get-TranslationApps) | Should Not Contain 'soulmate'
    }

    It 'does not translate navigation resources shared with spoken safety warnings' {
        $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $shared = @('HANP_EXIT', 'MISS_RAMP_TO_ICA', 'REQUEST_TAKE_OVER', 'UNHAND_STEERING_LEVEL_2', 'UNHAND_STEERING_LEVEL_3')
        foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $repoRoot 'translations/navigation') -Filter '*.xml')) {
            [xml]$document = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            foreach ($node in $document.SelectNodes('/resources/*[@name]')) {
                ($shared -contains $node.GetAttribute('name')) | Should Be $false
            }
        }
    }

    It 'keeps speech commands and technical identifiers out of the new reviewed overlays' {
        $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $excluded = @{
            wecarflow = @(
                'PAL_BOOT_COMPLETE', 'splash_sp_name', 'n_tts_text_annotation',
                'm_main_order', 'm_main_playlist', 'm_main_random', 'm_main_single', 'm_tts_data_init',
                'close_play_list', 'like_now', 'm_already_open', 'm_already_the_first', 'm_already_the_last',
                'm_audio_book_no_next', 'm_audio_book_no_pre', 'm_can_play_song_list', 'm_cannot_like',
                'm_cannot_like_songlist', 'm_cannot_switch_mode', 'm_cannot_switch_shuffle_mode',
                'm_close_list', 'm_current_song', 'm_current_song_no_author', 'm_enter_casual',
                'm_favor_not_empty', 'm_favor_open', 'm_is_playing', 'm_like_done', 'm_like_list_close_list',
                'm_main_like_list', 'm_ok', 'm_ok_close', 'm_playlist_close_playlist',
                'm_playlist_next_page', 'm_playlist_pre_page', 'm_unlike_done',
                'n_tts_audio_deng', 'n_tts_audio_ding', 'n_tts_audio_dong', 'n_tts_audio_weng',
                'not_found', 'not_support_cmd', 'open_play_list', 'play_you_like_song',
                'skip_cannot_play', 'unlike_now'
            )
            carsignal = @('key_guard_time_week', 'abbrev_day_month_year')
            activityresolver = @(
                'car_ui_ime_wide_screen_system_property_name', 'car_ui_installer_process_name',
                'car_ui_scrollbar_component', 'car_ui_ellipsis', 'summary_collapsed_preference_list'
            )
            carsettings = @(
                'settings_package', 'car_ui_ime_wide_screen_system_property_name',
                'car_ui_installer_process_name', 'car_ui_scrollbar_component',
                'wifi_dns1_hint', 'wifi_dns2_hint', 'wifi_gateway_hint', 'wifi_ip_address_hint',
                'wifi_network_prefix_length_hint', 'reset_network_fallback_subscription_name',
                'units_list_entry', 'units_ratio', 'units_ratio_denominator', 'units_ratio_numerator'
            )
        }
        foreach ($app in $excluded.Keys) {
            foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $repoRoot "translations/$app") -Filter '*.xml')) {
                [xml]$document = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
                foreach ($node in $document.SelectNodes('/resources/*[@name]')) {
                    ($excluded[$app] -contains $node.GetAttribute('name')) | Should Be $false
                    if ($app -eq 'carsettings') {
                        $node.GetAttribute('name') | Should Not Match '^units_unit_abbreviation_'
                    }
                }
            }
        }
    }

    It 'returns the expected build context for a user-facing app' {
        . "$PSScriptRoot/../translation-tools.ps1"

        $context = Get-OverlayBuildContext -RepoRoot 'C:\Repo' -App 'setting'

        $context.ProjectRoot | Should Be 'C:\Repo\source code\ruvoyahoverlaysetting'
        $context.ApkPath | Should Be 'C:\Repo\source code\ruvoyahoverlaysetting\app\build\outputs\apk\debug\ru.voyah.overlay.setting.apk'
    }
}

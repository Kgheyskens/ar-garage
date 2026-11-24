# Seizoens-app-icoon installeren (eenmalig).
#
# Gebruik, vanuit de map ar-garage:
#   powershell -ExecutionPolicy Bypass -File tools\android\thema_icoon_installeren.ps1
#
# Wat het doet:
# 1. MainActivity.kt krijgt een MethodChannel "streetforge/icon" (lib/theme/app_icon.dart roept die aan).
# 2. AndroidManifest.xml: het opstartfilter (MAIN/LAUNCHER) verhuist van MainActivity naar vier
#    activity-aliassen (.IconDefault, .IconChristmas, .IconHalloween, .IconEaster, .IconToon, .IconDesert),
#    elk met een eigen icoon.
#    Er staat er altijd precies één aan.
# De iconen zelf staan in android/app/src/main/res/mipmap-*/ic_launcher_<thema>*.png (tools/icons/make_season_icons.py).
#
# Ongedaan maken: git checkout -- android/app/src/main/AndroidManifest.xml  (en MainActivity.kt)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$main = Join-Path $root 'android\app\src\main'
$manifestPath = Join-Path $main 'AndroidManifest.xml'
$utf8 = New-Object System.Text.UTF8Encoding($false)
if (-not (Test-Path $manifestPath)) { throw "Niet gevonden: $manifestPath. Voer dit uit vanuit de map ar-garage." }

# ------------------------------------------------------------------ 1. MainActivity.kt

$activityFile = Get-ChildItem -Path $main -Recurse -Include 'MainActivity.kt', 'MainActivity.java' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $activityFile) { throw 'MainActivity.kt niet gevonden onder android\app\src\main.' }
$src = [System.IO.File]::ReadAllText($activityFile.FullName)

if ($src -match 'streetforge/icon') {
    Write-Host 'MainActivity: al aangepast.'
} elseif ($activityFile.Extension -ne '.kt') {
    throw "MainActivity is Java ($($activityFile.FullName)). Stuur dit bestand door, dan pas ik het aan."
} else {
    if ($src -notmatch '(?m)^\s*package\s+([\w\.]+)') { throw 'Geen package-regel gevonden in MainActivity.kt.' }
    $pkg = $Matches[1]
    $rest = ($src -replace '(?m)^\s*package.*$', '' -replace '(?m)^\s*import.*$', '').Trim()
    # gewone Flutter-activity of die van flutter_unity_widget (FlutterUnityActivity erft van FlutterActivity)
    if ($rest -notmatch '^class\s+MainActivity\s*:\s*(FlutterActivity|FlutterUnityActivity)\(\)\s*(\{\s*\})?$') {
        throw "MainActivity.kt bevat al eigen code. Stuur het bestand door ($($activityFile.FullName)), dan voeg ik het kanaal toe."
    }
    $base = $Matches[1]
    $baseImport = if ($base -eq 'FlutterUnityActivity') { 'com.xraph.plugin.flutter_unity_widget.FlutterUnityActivity' } else { 'io.flutter.embedding.android.FlutterActivity' }
    $kotlin = @"
package $pkg

import android.content.ComponentName
import android.content.pm.PackageManager
import $baseImport
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : $base() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // App-icoon per seizoen (lib/theme/app_icon.dart): activity-aliassen .IconDefault, .IconChristmas, ...
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "streetforge/icon").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "current" -> result.success(currentIcon())
                    "set" -> result.success(setIcon(call.argument<String>("name") ?: "default"))
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("icon", e.message, null)
            }
        }
    }

    private fun aliases(): List<String> {
        @Suppress("DEPRECATION")
        val info = packageManager.getPackageInfo(packageName, PackageManager.GET_ACTIVITIES or PackageManager.MATCH_DISABLED_COMPONENTS)
        return info.activities?.filter { it.targetActivity != null && it.name.contains(".Icon") }?.map { it.name } ?: emptyList()
    }

    private fun isOn(alias: String): Boolean =
        when (packageManager.getComponentEnabledSetting(ComponentName(packageName, alias))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            else -> alias.endsWith(".IconDefault")   // zoals in de manifest
        }

    private fun currentIcon(): String {
        val on = aliases().firstOrNull { isOn(it) } ?: return "default"
        return on.substringAfterLast(".Icon").replaceFirstChar { it.lowercase() }
    }

    private fun setIcon(name: String): Boolean {
        val all = aliases()
        val target = all.firstOrNull { it.endsWith(".Icon" + name.replaceFirstChar { c -> c.uppercase() }) } ?: return false
        // eerst het nieuwe aanzetten, dan de rest uit (er staat dus nooit geen icoon)
        packageManager.setComponentEnabledSetting(ComponentName(packageName, target),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        for (a in all) if (a != target) packageManager.setComponentEnabledSetting(ComponentName(packageName, a),
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        return true
    }
}
"@
    [System.IO.File]::WriteAllText($activityFile.FullName, $kotlin.Replace("`r`n", "`n"), $utf8)
    Write-Host "MainActivity: kanaal toegevoegd ($($activityFile.FullName))."
}

# ------------------------------------------------------------------ 2. AndroidManifest.xml

$doc = New-Object System.Xml.XmlDocument
$doc.PreserveWhitespace = $true
$doc.Load($manifestPath)
$ns = 'http://schemas.android.com/apk/res/android'
$app = $doc.SelectSingleNode('/manifest/application')
if (-not $app) { throw 'Geen <application> in AndroidManifest.xml.' }

function A($el, $name) { $el.GetAttribute($name, $ns) }
function SetA($el, $name, $value) {
    $attr = $doc.CreateAttribute('android', $name, $ns)
    $attr.Value = $value
    [void]$el.Attributes.Append($attr)
}

$existing = $app.ChildNodes | Where-Object { $_.LocalName -eq 'activity-alias' -and (A $_ 'name') -like '*.IconDefault' }
if ($existing) {
    Write-Host 'AndroidManifest.xml: aliassen staan er al.'
} else {
    $activity = $app.ChildNodes | Where-Object { $_.LocalName -eq 'activity' -and (A $_ 'name') -like '*MainActivity' } | Select-Object -First 1
    if (-not $activity) { throw 'Geen MainActivity in AndroidManifest.xml.' }
    $target = A $activity 'name'

    # het MAIN/LAUNCHER-filter weghalen bij MainActivity
    $launcher = $activity.ChildNodes | Where-Object {
        $_.LocalName -eq 'intent-filter' -and
        ($_.ChildNodes | Where-Object { $_.LocalName -eq 'action' -and (A $_ 'name') -eq 'android.intent.action.MAIN' }) -and
        ($_.ChildNodes | Where-Object { $_.LocalName -eq 'category' -and (A $_ 'name') -eq 'android.intent.category.LAUNCHER' })
    } | Select-Object -First 1
    if ($launcher) { [void]$activity.RemoveChild($launcher) } else { Write-Warning 'MainActivity had geen MAIN/LAUNCHER-filter.' }

    $defaultIcon = A $app 'icon'
    if (-not $defaultIcon) { $defaultIcon = '@mipmap/ic_launcher' }
    $res = Join-Path $main 'res'
    $hasRound = (Test-Path (Join-Path $res 'mipmap-anydpi-v26\ic_launcher_round.xml')) -or (Test-Path (Join-Path $res 'mipmap-mdpi\ic_launcher_round.png'))

    $after = $activity
    foreach ($t in @(
        @{ n = 'Default'; icon = $defaultIcon; round = $(if ($hasRound) { '@mipmap/ic_launcher_round' } else { $null }); on = 'true' },
        @{ n = 'Christmas'; icon = '@mipmap/ic_launcher_christmas'; round = '@mipmap/ic_launcher_christmas_round'; on = 'false' },
        @{ n = 'Halloween'; icon = '@mipmap/ic_launcher_halloween'; round = '@mipmap/ic_launcher_halloween_round'; on = 'false' },
        @{ n = 'Easter'; icon = '@mipmap/ic_launcher_easter'; round = '@mipmap/ic_launcher_easter_round'; on = 'false' },
        @{ n = 'Toon'; icon = '@mipmap/ic_launcher_toon'; round = '@mipmap/ic_launcher_toon_round'; on = 'false' },
        @{ n = 'Desert'; icon = '@mipmap/ic_launcher_desert'; round = '@mipmap/ic_launcher_desert_round'; on = 'false' })) {
        $alias = $doc.CreateElement('activity-alias')
        SetA $alias 'name' ".Icon$($t.n)"
        SetA $alias 'enabled' $t.on
        SetA $alias 'exported' 'true'
        SetA $alias 'icon' $t.icon
        if ($t.round) { SetA $alias 'roundIcon' $t.round }
        SetA $alias 'targetActivity' $target
        $filter = $doc.CreateElement('intent-filter')
        $action = $doc.CreateElement('action'); SetA $action 'name' 'android.intent.action.MAIN'
        $category = $doc.CreateElement('category'); SetA $category 'name' 'android.intent.category.LAUNCHER'
        [void]$filter.AppendChild($action)
        [void]$filter.AppendChild($category)
        [void]$alias.AppendChild($filter)
        [void]$app.InsertAfter($doc.CreateWhitespace("`n        "), $after)
        $ws = $after.NextSibling
        [void]$app.InsertAfter($alias, $ws)
        $after = $alias
    }

    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Encoding = $utf8
    $settings.OmitXmlDeclaration = -not ($doc.FirstChild -is [System.Xml.XmlDeclaration])
    $writer = [System.Xml.XmlWriter]::Create($manifestPath, $settings)
    $doc.Save($writer)
    $writer.Close()
    Write-Host 'AndroidManifest.xml: 6 icoon-aliassen toegevoegd.'
}

Write-Host ''
Write-Host 'Klaar. Het icoon wisselt enkel in een release-build:'
Write-Host '  flutter build apk --release --dart-define=MOCK_UNITY=false'
Write-Host '  flutter install --release'

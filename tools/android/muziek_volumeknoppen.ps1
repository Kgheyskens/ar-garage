# Volumeknoppen van de gsm altijd aan het mediavolume koppelen (de lobbymuziek).
# Zonder dit regelen de knoppen op sommige toestellen (bv. Samsung) het belvolume zolang er net niets speelt.
#
# Gebruik (vanuit de projectmap):  powershell -ExecutionPolicy Bypass -File tools\android\muziek_volumeknoppen.ps1
# Ongedaan maken: git checkout -- android/app/src/main/kotlin
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$main = Join-Path $root 'android\app\src\main'
$file = Get-ChildItem -Path $main -Recurse -Include 'MainActivity.kt' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $file) { throw 'MainActivity.kt niet gevonden onder android\app\src\main.' }

$src = [IO.File]::ReadAllText($file.FullName)
if ($src -match 'STREAM_MUSIC') {
    Write-Host "Al in orde: $($file.FullName)"
    exit 0
}

$line = "        // volumeknoppen regelen altijd het mediavolume (lobbymuziek, zie lib/theme/music.dart)`n" +
        "        volumeControlStream = android.media.AudioManager.STREAM_MUSIC"

$anchor = 'super.configureFlutterEngine(flutterEngine)'
if ($src.Contains($anchor)) {
    $src = $src.Replace($anchor, "$anchor`n$line")
} else {
    throw "Geen configureFlutterEngine gevonden in $($file.FullName). Stuur me dat bestand door, dan pas ik het aan."
}

[IO.File]::WriteAllText($file.FullName, $src, (New-Object Text.UTF8Encoding $false))
Write-Host "Aangepast: $($file.FullName)"
Write-Host 'Controleer met: git diff android'

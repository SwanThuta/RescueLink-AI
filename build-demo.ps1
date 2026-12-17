param(
    [string] $SdkPath = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }),
    [string] $KotlinCompiler = 'C:\Program Files\Android\Android Studio\plugins\Kotlin\kotlinc\bin\kotlinc.bat',
    [string] $R8Jar = 'C:\Program Files\Android\Android Studio\plugins\android\lib\r8.jar'
)

$ErrorActionPreference = 'Stop'

function Invoke-BuildTool {
    param([string] $Tool, [string[]] $Arguments)
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool exited with code $LASTEXITCODE" }
}

$platform = Get-ChildItem -LiteralPath (Join-Path $SdkPath 'platforms') -Directory |
    Where-Object { $_.Name -match '^android-(\d+)(\.\d+)?$' -and [int]$Matches[1] -ge 35 -and
        (Test-Path -LiteralPath (Join-Path $_.FullName 'android.jar')) } |
    Sort-Object { [version](($_.Name -replace '^android-', '') -replace '^(\d+)$', '$1.0') } -Descending |
    Select-Object -First 1
$tools = Get-ChildItem -LiteralPath (Join-Path $SdkPath 'build-tools') -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (-not $platform -or -not $tools -or -not (Test-Path -LiteralPath $KotlinCompiler)) {
    throw 'Install an Android SDK platform at API 35 or newer, Android build tools, and the Kotlin compiler included in Android Studio.'
}

$sourceRoot = Join-Path $PSScriptRoot 'app\src\main'
$out = Join-Path $PSScriptRoot 'app\build\local-demo'
$dexDir = Join-Path $out ('dex-' + [guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $dexDir -Force | Out-Null
$androidJar = Join-Path $platform.FullName 'android.jar'
$classes = Join-Path $dexDir 'app.jar'
$base = Join-Path $dexDir 'base.apk'
$aligned = Join-Path $dexDir 'aligned.apk'
$apk = Join-Path $out 'rescuelink-demo.apk'
$key = Join-Path $out 'debug.keystore'
$sources = Get-ChildItem -LiteralPath (Join-Path $sourceRoot 'kotlin') -Filter '*.kt' -Recurse | ForEach-Object FullName

Invoke-BuildTool $KotlinCompiler (@('-jvm-target', '17', '-classpath', $androidJar, '-include-runtime', '-d', $classes) + $sources)
$dexArguments = @('--lib', $androidJar, '--min-api', '26', '--output', $dexDir, $classes)
if (Test-Path -LiteralPath $R8Jar) {
    Invoke-BuildTool 'java' (@('-cp', $R8Jar, 'com.android.tools.r8.D8') + $dexArguments)
} else {
    Invoke-BuildTool (Join-Path $tools.FullName 'd8.bat') $dexArguments
}
Invoke-BuildTool (Join-Path $tools.FullName 'aapt2.exe') @('link', '-I', $androidJar, '--manifest', (Join-Path $sourceRoot 'AndroidManifest.xml'), '--min-sdk-version', '26', '--target-sdk-version', '35', '--version-code', '1', '--version-name', '0.1-demo', '-o', $base)
$dexFiles = @(Get-ChildItem -LiteralPath $dexDir -Filter 'classes*.dex' | ForEach-Object Name)
Push-Location -LiteralPath $dexDir
try {
    Invoke-BuildTool 'jar' (@('--update', '--file', $base) + $dexFiles)
} finally {
    Pop-Location
}
Invoke-BuildTool (Join-Path $tools.FullName 'zipalign.exe') @('-f', '4', $base, $aligned)
if (-not (Test-Path -LiteralPath $key)) {
    Invoke-BuildTool 'keytool' @('-genkeypair', '-keystore', $key, '-storepass', 'android', '-keypass', 'android', '-alias', 'androiddebugkey', '-dname', 'CN=RescueLink Demo', '-keyalg', 'RSA', '-keysize', '2048', '-validity', '3650')
}
Invoke-BuildTool (Join-Path $tools.FullName 'apksigner.bat') @('sign', '--ks', $key, '--ks-pass', 'pass:android', '--key-pass', 'pass:android', '--out', $apk, $aligned)
Invoke-BuildTool (Join-Path $tools.FullName 'apksigner.bat') @('verify', $apk)
Write-Output $apk

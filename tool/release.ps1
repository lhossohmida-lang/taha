# Builds a new version and publishes it as a GitHub release. Installed apps
# pick it up on their next start.
#
#   .\tool\release.ps1 -Version 1.2.0 -Notes "what changed"
#   .\tool\release.ps1 -Version 1.2.0 -DryRun      (build only, publish nothing)
#
# Keep this file ASCII: Windows PowerShell 5.1 misreads UTF-8 without BOM.
param(
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$Notes = "Update",
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)

if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Version must look like 1.2.0" }

$repo = 'lhossohmida-lang/taha'
$iscc = "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Assert-Ok($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed" } }

# Version number lives in two places; a test checks they agree.
$pubspec = [IO.File]::ReadAllText("$PWD\pubspec.yaml", $utf8)
$match = [regex]::Match($pubspec, '(?m)^version:\s*([\d.]+)\+(\d+)')
if (-not $match.Success) { throw "No version line in pubspec.yaml" }
if ($match.Groups[1].Value -ne $Version) {
    $build = [int]$match.Groups[2].Value + 1
    $pubspec = $pubspec.Remove($match.Index, $match.Length).Insert($match.Index, "version: $Version+$build")
    [IO.File]::WriteAllText("$PWD\pubspec.yaml", $pubspec, $utf8)

    $constants = "$PWD\lib\core\constants\app_constants.dart"
    $code = [IO.File]::ReadAllText($constants, $utf8)
    $code = $code -replace "appVersion = '[\d.]+'", "appVersion = '$Version'"
    [IO.File]::WriteAllText($constants, $code, $utf8)
}

flutter test; Assert-Ok 'tests'
flutter build windows --release; Assert-Ok 'windows build'
& $iscc "/DAppVer=$Version" windows_setup.iss | Select-Object -Last 3; Assert-Ok 'installer'
flutter build apk --release; Assert-Ok 'apk build'

$setup = "build\windows\installer\TahaBoutique_Setup.exe"
$apk = "build\windows\installer\TahaBoutique.apk"
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" $apk -Force

if ($DryRun) {
    Write-Host "Dry run. Built: $setup and $apk. Nothing published."
    exit 0
}

gh release create "v$Version" $setup $apk --repo $repo --title "v$Version" --notes $Notes
Assert-Ok 'publish'
Write-Host "Published v$Version"

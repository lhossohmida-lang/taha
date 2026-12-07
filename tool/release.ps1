# Publishes a new version as a GitHub release. Installed apps pick it up on
# their next start.
#
#   .\tool\release.ps1 -Version 1.2.0 -Notes "what changed"
#   .\tool\release.ps1 -Version 1.2.0 -Draft     (everything, but not visible yet)
#
# The Windows installer is built on GitHub (.github/workflows/windows-build.yml).
# The APK is built here, because Android only accepts updates signed with the
# same key as the installed app, and that key is on this PC.
#
# Keep this file ASCII: Windows PowerShell 5.1 misreads UTF-8 without BOM.
param(
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$Notes = "Update",
    [switch]$Draft
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)

if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Version must look like 1.2.0" }

$repo = 'lhossohmida-lang/taha'
$remote = 'taha-repo'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Assert-Ok($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed" } }

# GitHub builds what is committed; the APK builds what is on disk. Keep them equal.
if (git status --porcelain) { throw "Commit your changes first." }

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
flutter build apk --release; Assert-Ok 'apk build'

if (git status --porcelain) {
    git add pubspec.yaml pubspec.lock lib/core/constants/app_constants.dart
    git commit -m "release: v$Version"; Assert-Ok 'commit'
}
git push $remote HEAD:main; Assert-Ok 'push'
$sha = git rev-parse HEAD

gh workflow run windows-build.yml --repo $repo --ref main; Assert-Ok 'start cloud build'
$run = $null
foreach ($i in 1..30) {
    Start-Sleep -Seconds 5
    $run = gh run list --repo $repo --workflow windows-build.yml --commit $sha --limit 1 --json databaseId --jq '.[0].databaseId'
    if ($run) { break }
}
if (-not $run) { throw "Cloud build did not start" }
gh run watch $run --repo $repo --exit-status; Assert-Ok 'cloud build'

$out = "build\release"
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
gh run download $run --repo $repo --name installer --dir $out; Assert-Ok 'download installer'
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" "$out\TahaBoutique.apk"

$extra = @()
if ($Draft) { $extra += '--draft' }
gh release create "v$Version" "$out\TahaBoutique_Setup.exe" "$out\TahaBoutique.apk" --repo $repo --target $sha --title "v$Version" --notes $Notes @extra
Assert-Ok 'publish'
Write-Host "Release v$Version created. Files in $out"

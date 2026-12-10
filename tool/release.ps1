<#
.SYNOPSIS
Builds the app for Windows and Android and publishes both as a GitHub
release of the version in pubspec.yaml.

.DESCRIPTION
Bump `version:` in pubspec.yaml and commit first: the release is tagged on
the current commit, so the tree must be clean. The script then
  1. builds the Windows release and an arm64 APK (skip with -SkipBuild),
  2. packs the Windows build into a zip and a setup exe
     (tool\package_windows.ps1),
  3. pushes the commit, tags it v<version> and creates the GitHub release
     with those and Tasks-<version>-android-arm64.apk attached.
Publishing the release starts .github/workflows/desktop.yml, which adds
the x64 Windows and the Linux builds.
Release notes default to the commit subjects since the previous tag.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool\release.ps1
#>
param(
    [switch]$SkipBuild,
    # Markdown for the release page instead of the commit subjects.
    [string]$Notes
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# Native tools do not stop the script on failure by themselves.
function Invoke-Checked {
    param([string]$Tool, [string[]]$Arguments)
    & $Tool @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Tool $($Arguments -join ' ') failed ($LASTEXITCODE)." }
}

$version = (Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value
$tag = "v$version"
if (git status --porcelain) { throw 'Commit everything first: the release is tagged on the current commit.' }
if (git tag --list $tag) { throw "$tag exists already. Bump the version in pubspec.yaml." }

if (-not $SkipBuild) {
    Invoke-Checked flutter @('build', 'windows', '--release')
    Invoke-Checked flutter @('build', 'apk', '--release', '--target-platform', 'android-arm64')
}

$apk = 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path $apk)) { throw 'No release APK found.' }

$out = Join-Path $root 'build\release'
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
# The zip and the setup exe; fails unless the build carries this version.
$windowsFiles = @(& (Join-Path $PSScriptRoot 'package_windows.ps1') -Root $root -OutDir $out)
$arch = ([IO.Path]::GetFileNameWithoutExtension($windowsFiles[0]) -split '-')[-1]
$apkOut = Join-Path $out "Tasks-$version-android-arm64.apk"
Copy-Item $apk $apkOut

if (-not $Notes) {
    # Windows PowerShell turns a native tool's stderr into a terminating
    # error under 'Stop'; the first release has no previous tag to find.
    $ErrorActionPreference = 'Continue'
    $previous = git describe --tags --abbrev=0 2>$null
    $ErrorActionPreference = 'Stop'
    $range = if ($previous) { "$previous..HEAD" } else { 'HEAD' }
    $Notes = (git log --pretty='- %s' $range) -join "`n"
}
$notesFile = Join-Path $out 'notes.md'
Set-Content -Encoding utf8 -Path $notesFile -Value @"
$Notes

**Windows:** download and run ``Tasks-$version-windows-<arm64|x64>-setup.exe``, or unzip the zip and double-click ``Install.cmd``. Both install for the current user, without administrator rights, and update an earlier installation; your tasks are kept. Windows warns about an unknown publisher because the app is not signed: choose *More info*, then *Run anyway*. The $arch build is attached right away; the x64 and Linux builds follow a few minutes later from GitHub Actions.

**Linux:** unpack ``Tasks-$version-linux-<x64|arm64>.tar.gz`` and run ``./install.sh``.

**Android:** open the APK on the phone and allow installing from this source. It is signed with the debug key, so it installs over earlier builds from this repository but not over a store version.
"@

Invoke-Checked git @('push')
Invoke-Checked git @('tag', $tag)
Invoke-Checked git @('push', 'origin', $tag)
Invoke-Checked gh (@('release', 'create', $tag) + $windowsFiles + @($apkOut, '--title', "Tasks $version", '--notes-file', $notesFile))
Write-Output "Released $tag"

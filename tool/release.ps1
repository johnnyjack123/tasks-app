<#
.SYNOPSIS
Builds the app for Windows and Android and publishes both as a GitHub
release of the version in pubspec.yaml.

.DESCRIPTION
Bump `version:` in pubspec.yaml and commit first: the release is tagged on
the current commit, so the tree must be clean. The script then
  1. builds the Windows release and an arm64 APK (skip with -SkipBuild),
  2. packs the Windows build with install.ps1, uninstall.ps1 and
     Install.cmd into Tasks-<version>-windows-<arch>.zip,
  3. pushes the commit, tags it v<version> and creates the GitHub release
     with the zip and Tasks-<version>-android-arm64.apk attached.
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

$exeName = 'todo_app.exe'
$windowsBuild = Get-ChildItem -Path 'build\windows' -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName "runner\Release\$exeName") } |
    Sort-Object { (Get-Item (Join-Path $_.FullName "runner\Release\$exeName")).LastWriteTime } -Descending |
    Select-Object -First 1
if (-not $windowsBuild) { throw 'No Windows release build found.' }
$arch = $windowsBuild.Name
$builtVersion = ((Get-Item (Join-Path $windowsBuild.FullName "runner\Release\$exeName")).VersionInfo.ProductVersion -split '\+')[0]
if ($builtVersion -ne $version) { throw "The Windows build is $builtVersion, pubspec.yaml says $version. Build again." }
$apk = 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path $apk)) { throw 'No release APK found.' }

$out = Join-Path $root 'build\release'
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
$name = "Tasks-$version-windows-$arch"
$stage = Join-Path $out $name
New-Item -ItemType Directory -Force (Join-Path $stage 'app') | Out-Null
Copy-Item -Recurse (Join-Path $windowsBuild.FullName 'runner\Release\*') (Join-Path $stage 'app')
Copy-Item 'tool\install_windows.ps1' (Join-Path $stage 'install.ps1')
Copy-Item 'tool\uninstall_windows.ps1' (Join-Path $stage 'uninstall_windows.ps1')
# Double-clickable; PowerShell scripts are not by default.
Set-Content -Encoding ascii -Path (Join-Path $stage 'Install.cmd') -Value @(
    '@echo off',
    'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"',
    'pause'
)
$zip = Join-Path $out "$name.zip"
Compress-Archive -Path $stage -DestinationPath $zip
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

**Windows ($arch):** unzip, then double-click ``Install.cmd``. It installs for the current user, without administrator rights, and updates an earlier installation; your tasks are kept.

**Android:** open the APK on the phone and allow installing from this source. It is signed with the debug key, so it installs over earlier builds from this repository but not over a store version.
"@

Invoke-Checked git @('push')
Invoke-Checked git @('tag', $tag)
Invoke-Checked git @('push', 'origin', $tag)
Invoke-Checked gh @('release', 'create', $tag, $zip, $apkOut, '--title', "Tasks $version", '--notes-file', $notesFile)
Write-Output "Released $tag"

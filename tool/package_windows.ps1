<#
.SYNOPSIS
Packs the newest Windows release build into the downloads of a release:
Tasks-<version>-windows-<arch>.zip and Tasks-<version>-windows-<arch>-setup.exe.

.DESCRIPTION
The zip holds the app folder with install.ps1, uninstall_windows.ps1 and a
double-clickable Install.cmd. The setup exe is the same, self-extracting:
it unpacks to a temporary folder, runs install.ps1 and starts the app.

A Flutter app is an exe plus its engine DLL and data folder, so the exe
alone cannot run; the setup is the single file to download.

Writes the paths of the created files to the pipeline. Used by release.ps1
and by .github/workflows/desktop.yml.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1
#>
param(
    # Repository whose build and install scripts are packed.
    [string]$Root = (Split-Path -Parent $PSScriptRoot),
    [string]$OutDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'build\release')
)

$ErrorActionPreference = 'Stop'
$exeName = 'todo_app.exe'

$version = (Select-String -Path (Join-Path $Root 'pubspec.yaml') -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value
$windowsBuild = Get-ChildItem -Path (Join-Path $Root 'build\windows') -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName "runner\Release\$exeName") } |
    Sort-Object { (Get-Item (Join-Path $_.FullName "runner\Release\$exeName")).LastWriteTime } -Descending |
    Select-Object -First 1
if (-not $windowsBuild) { throw 'No Windows release build found.' }
$arch = $windowsBuild.Name
$release = Join-Path $windowsBuild.FullName 'runner\Release'
$builtVersion = ((Get-Item (Join-Path $release $exeName)).VersionInfo.ProductVersion -split '\+')[0]
if ($builtVersion -ne $version) { throw "The Windows build is $builtVersion, pubspec.yaml says $version. Build again." }

$name = "Tasks-$version-windows-$arch"
$stage = Join-Path $OutDir $name
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force (Join-Path $stage 'app') | Out-Null
Copy-Item -Recurse (Join-Path $release '*') (Join-Path $stage 'app')
Copy-Item (Join-Path $Root 'tool\install_windows.ps1') (Join-Path $stage 'install.ps1')
Copy-Item (Join-Path $Root 'tool\uninstall_windows.ps1') (Join-Path $stage 'uninstall_windows.ps1')
# Double-clickable; PowerShell scripts are not by default.
Set-Content -Encoding ascii -Path (Join-Path $stage 'Install.cmd') -Value @(
    '@echo off',
    'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"',
    'pause'
)
$zip = Join-Path $OutDir "$name.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Compress-Archive -Path $stage -DestinationPath $zip

# The setup: IExpress, part of Windows, packs files into a self-extracting
# exe. It cannot hold folders, so the app travels as a zip next to a script
# that unpacks and installs it. The stub is the system's own wextract.exe,
# so the setup runs natively on the architecture it was made on, without
# asking for administrator rights (asInvoker).
$work = Join-Path $OutDir 'setup-work'
# IExpress fails (exit 1, no message) when given its SED file in quotes, so
# the path must not need any.
if ($work.Contains(' ')) { throw "IExpress cannot build in a path with spaces: $work" }
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory -Force $work | Out-Null
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath (Join-Path $work 'payload.zip')
Set-Content -Encoding ascii -Path (Join-Path $work 'setup.cmd') -Value @(
    '@echo off',
    'set "DEST=%TEMP%\Tasks-setup-%RANDOM%%RANDOM%"',
    'mkdir "%DEST%" || exit /b 1',
    '"%SystemRoot%\System32\tar.exe" -xf "%~dp0payload.zip" -C "%DEST%" || exit /b 1',
    'powershell -NoProfile -ExecutionPolicy Bypass -File "%DEST%\install.ps1"',
    'set "RESULT=%ERRORLEVEL%"',
    'rmdir /s /q "%DEST%"',
    'if not "%RESULT%"=="0" pause',
    'if "%RESULT%"=="0" start "" "%LOCALAPPDATA%\Programs\Tasks\todo_app.exe"',
    'exit /b %RESULT%'
)
$setup = Join-Path $OutDir "$name-setup.exe"
if (Test-Path $setup) { Remove-Item -Force $setup }
$sed = Join-Path $work 'setup.sed'
$built = Join-Path $work 'setup.exe'
Set-Content -Encoding ascii -Path $sed -Value @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=%InstallPrompt%
DisplayLicense=%DisplayLicense%
FinishMessage=%FinishMessage%
TargetName=%TargetName%
FriendlyName=%FriendlyName%
AppLaunched=%AppLaunched%
PostInstallCmd=%PostInstallCmd%
AdminQuietInstCmd=%AdminQuietInstCmd%
UserQuietInstCmd=%UserQuietInstCmd%
SourceFiles=SourceFiles
[Strings]
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$built
FriendlyName=Tasks $version
AppLaunched=cmd.exe /c setup.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
FILE0="setup.cmd"
FILE1="payload.zip"
[SourceFiles]
SourceFiles0=$work\
[SourceFiles0]
%FILE0%=
%FILE1%=
"@
$iexpress = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\iexpress.exe') `
    -ArgumentList '/N', '/Q', $sed -Wait -PassThru
if ($iexpress.ExitCode -ne 0 -or -not (Test-Path $built)) { throw "IExpress failed ($($iexpress.ExitCode))." }
Move-Item $built $setup
Remove-Item -Recurse -Force $work

$zip
$setup

<#
.SYNOPSIS
Installs the release build for the current user, like any other app: copied
to %LOCALAPPDATA%\Programs\<Name>, listed in the Start menu, and removable
under Settings > Apps. No administrator rights needed.

.DESCRIPTION
Run `flutter build windows --release` first. Running this again updates the
installation; a running copy is closed first, which saves its data.
The tasks themselves live in %APPDATA%\dev.todoapp\todo_app and are neither
copied nor touched.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1
#>
param(
    # Start menu name. Windows search finds the app by this name.
    [string]$Name = 'Tasks'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$exeName = 'todo_app.exe'

# The newest release build of either architecture.
$build = Get-ChildItem -Path (Join-Path $root 'build\windows') -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'runner\Release' } |
    Where-Object { Test-Path (Join-Path $_ $exeName) } |
    Sort-Object { (Get-Item (Join-Path $_ $exeName)).LastWriteTime } -Descending |
    Select-Object -First 1
if (-not $build) {
    throw "No release build found. Run 'flutter build windows --release' first."
}

$target = Join-Path $env:LOCALAPPDATA "Programs\$Name"
$shortcut = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\$Name.lnk"
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\dev.todoapp.todo_app'

# Files of a running copy are locked. Closing it the normal way lets it
# write pending changes first.
$running = Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exeName)) -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith($target, [StringComparison]::OrdinalIgnoreCase) }
foreach ($process in $running) {
    [void]$process.CloseMainWindow()
    if (-not $process.WaitForExit(10000)) {
        throw "$Name is still running. Close it and run this again."
    }
}

if (Test-Path $target) { Remove-Item -Recurse -Force $target }
New-Item -ItemType Directory -Force $target | Out-Null
Copy-Item -Recurse -Force (Join-Path $build '*') $target
Copy-Item -Force (Join-Path $PSScriptRoot 'uninstall_windows.ps1') (Join-Path $target 'uninstall.ps1')
$exe = Join-Path $target $exeName

$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut($shortcut)
$link.TargetPath = $exe
$link.WorkingDirectory = $target
$link.IconLocation = "$exe,0"
$link.Description = $Name
$link.Save()

$version = (Select-String -Path (Join-Path $root 'pubspec.yaml') -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value
$sizeKb = [int]((Get-ChildItem -Recurse -File $target | Measure-Object -Sum Length).Sum / 1KB)
New-Item -Force $uninstallKey | Out-Null
$entries = @{
    DisplayName     = $Name
    DisplayVersion  = $version
    DisplayIcon     = "$exe,0"
    InstallLocation = $target
    UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$target\uninstall.ps1`" -Name `"$Name`""
}
foreach ($entry in $entries.GetEnumerator()) {
    New-ItemProperty -Path $uninstallKey -Name $entry.Key -Value $entry.Value -PropertyType String -Force | Out-Null
}
New-ItemProperty -Path $uninstallKey -Name EstimatedSize -Value $sizeKb -PropertyType DWord -Force | Out-Null
New-ItemProperty -Path $uninstallKey -Name NoModify -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty -Path $uninstallKey -Name NoRepair -Value 1 -PropertyType DWord -Force | Out-Null

Write-Output "Installed $Name $version from $build"
Write-Output "  App:        $target"
Write-Output "  Start menu: $shortcut"

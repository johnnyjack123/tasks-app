<#
.SYNOPSIS
Removes what install_windows.ps1 installed: the program folder, the Start
menu entry and the entry under Settings > Apps.

.DESCRIPTION
Also removes the background sync task and the reminder registration. The
tasks in %APPDATA%\dev.todoapp\todo_app stay, so a later installation
finds them again. Delete that folder by hand to remove them too.
#>
param(
    [string]$Name = 'Tasks'
)

$ErrorActionPreference = 'Stop'
$target = Join-Path $env:LOCALAPPDATA "Programs\$Name"
$shortcut = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\$Name.lnk"
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\dev.todoapp.todo_app'

$running = Get-Process -Name 'todo_app' -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith($target, [StringComparison]::OrdinalIgnoreCase) }
foreach ($process in $running) {
    [void]$process.CloseMainWindow()
    if (-not $process.WaitForExit(10000)) {
        throw "$Name is still running. Close it and run this again."
    }
}

if (Test-Path $shortcut) { Remove-Item -Force $shortcut }
Unregister-ScheduledTask -TaskName "$Name Sync" -Confirm:$false -ErrorAction SilentlyContinue
# Registered by the app for its reminders (lib/platform/notifications.dart,
# windows/runner/main.cpp).
foreach ($key in @(
    'HKCU:\Software\Classes\CLSID\{6f0f4c4b-3d5e-4a8f-9b0e-2c1d7a5e8b91}',
    'HKCU:\Software\Classes\AppUserModelId\dev.todoapp.Tasks'
)) {
    if (Test-Path $key) { Remove-Item -Recurse -Force $key }
}
if (Test-Path $uninstallKey) { Remove-Item -Recurse -Force $uninstallKey }
# This script may run from inside the folder it deletes.
Set-Location $env:TEMP
if (Test-Path $target) { Remove-Item -Recurse -Force $target }

Write-Output "Removed $Name. Your tasks are still in $env:APPDATA\dev.todoapp\todo_app."

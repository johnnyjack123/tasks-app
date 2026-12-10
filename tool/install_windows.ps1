<#
.SYNOPSIS
Installs the release build for the current user, like any other app: copied
to %LOCALAPPDATA%\Programs\<Name>, listed in the Start menu, and removable
under Settings > Apps. No administrator rights needed.

.DESCRIPTION
Installs the app folder next to this script (as in a release zip), or else
the newest `flutter build windows --release` of this repository. Running it
again updates the installation; a running copy is closed first, which saves
its data.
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

# A release zip carries the app in an 'app' folder; a checkout has build outputs.
$bundled = Join-Path $PSScriptRoot 'app'
$build = if (Test-Path (Join-Path $bundled $exeName)) { $bundled } else {
    # The newest release build of either architecture.
    Get-ChildItem -Path (Join-Path $root 'build\windows') -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'runner\Release' } |
    Where-Object { Test-Path (Join-Path $_ $exeName) } |
    Sort-Object { (Get-Item (Join-Path $_ $exeName)).LastWriteTime } -Descending |
    Select-Object -First 1
}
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
# Files from a downloaded zip carry the internet zone mark, which would make
# SmartScreen warn on every start.
Get-ChildItem -Recurse -File $target | Unblock-File
Copy-Item -Force (Join-Path $PSScriptRoot 'uninstall_windows.ps1') (Join-Path $target 'uninstall.ps1')
$exe = Join-Path $target $exeName

$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut($shortcut)
$link.TargetPath = $exe
$link.WorkingDirectory = $target
$link.IconLocation = "$exe,0"
$link.Description = $Name
$link.Save()

# The build embeds pubspec.yaml's version, e.g. "0.2.0+2".
$version = ((Get-Item $exe).VersionInfo.ProductVersion -split '\+')[0]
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

# Reminders. Windows silently drops a scheduled notification from a sender
# that has never shown one, so show one once without a banner and remove it
# at once. The sender registration is the one the app writes on every start
# (flutter_local_notifications; GUID as in lib/platform/notifications.dart).
$aumid = 'dev.todoapp.Tasks'
$aumidKey = "HKCU:\Software\Classes\AppUserModelId\$aumid"
New-Item -Force $aumidKey | Out-Null
New-ItemProperty -Path $aumidKey -Name DisplayName -Value 'Tasks' -PropertyType String -Force | Out-Null
New-ItemProperty -Path $aumidKey -Name IconUri -Value (Join-Path $target 'app_icon.ico') -PropertyType String -Force | Out-Null
New-ItemProperty -Path $aumidKey -Name CustomActivator -Value '{6f0f4c4b-3d5e-4a8f-9b0e-2c1d7a5e8b91}' -PropertyType String -Force | Out-Null
try {
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
    $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
    $xml.LoadXml('<toast><visual><binding template="ToastGeneric"><text>Tasks</text></binding></visual></toast>')
    $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
    $toast.Tag = 'setup'
    $toast.Group = 'setup'
    $toast.SuppressPopup = $true
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($aumid).Show($toast)
    Start-Sleep -Milliseconds 500
    [Windows.UI.Notifications.ToastNotificationManager]::History.Remove('setup', 'setup', $aumid)
} catch {
    Write-Warning "Reminders may not show until the app has shown one notification: $_"
}

# Syncs every 15 minutes while the app is closed, so edits made offline
# reach the server and reminders from other devices get scheduled. Each run
# takes seconds and then ends; nothing stays in memory in between. The run
# skips itself while the app is open (windows/runner/main.cpp).
$syncTask = "$Name Sync"
$user = "$env:USERDOMAIN\$env:USERNAME"
$triggers = @(
    New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 15)
    New-ScheduledTaskTrigger -AtLogOn -User $user
)
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -StartWhenAvailable -RunOnlyIfNetworkAvailable -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName $syncTask -Force `
    -Description "Syncs $Name with Nextcloud while the app is closed." `
    -Action (New-ScheduledTaskAction -Execute $exe -Argument '--background-sync') `
    -Trigger $triggers -Settings $taskSettings `
    -Principal (New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited) | Out-Null

Write-Output "Installed $Name $version from $build"
Write-Output "  App:        $target"
Write-Output "  Start menu: $shortcut"
Write-Output "  Background: Task Scheduler task '$syncTask', every 15 minutes"

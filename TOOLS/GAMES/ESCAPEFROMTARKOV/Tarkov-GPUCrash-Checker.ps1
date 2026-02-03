param(
  [int]$Days = 7,
  [string]$OutDir = (Join-Path $env:USERPROFILE ("Desktop\\EFT_Checker_" + (Get-Date -Format "yyyyMMdd_HHmmss"))),
  [switch]$IncludeDxDiag
)

$ErrorActionPreference = "Stop"

function Write-Section($path, $title) {
  Add-Content -Path $path -Value ""
  Add-Content -Path $path -Value ("==== " + $title + " ====")
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$report = Join-Path $OutDir "report.txt"

Add-Content -Path $report -Value ("Generated: " + (Get-Date))
Add-Content -Path $report -Value ("Machine:   " + $env:COMPUTERNAME)
Add-Content -Path $report -Value ("User:      " + $env:USERNAME)

Write-Section $report "OS"
$os = Get-CimInstance Win32_OperatingSystem
Add-Content $report ("Caption:   " + $os.Caption)
Add-Content $report ("Version:   " + $os.Version)
Add-Content $report ("Build:     " + $os.BuildNumber)

Write-Section $report "GPU"
$gpus = Get-CimInstance Win32_VideoController
$gpus | ForEach-Object {
  Add-Content $report ("Name:       " + $_.Name)
  Add-Content $report ("DriverVer:  " + $_.DriverVersion)
  Add-Content $report ("DriverDate: " + $_.DriverDate)
  Add-Content $report ("RAM:        " + $_.AdapterRAM)
  Add-Content $report ("RefreshHz:  " + $_.CurrentRefreshRate)
  Add-Content $report ""
}

Write-Section $report "Display Drivers (PnP)"
$drivers = Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.ClassName -eq "Display" }
$drivers | ForEach-Object {
  Add-Content $report ("Device:     " + $_.DeviceName)
  Add-Content $report ("Provider:   " + $_.Manufacturer)
  Add-Content $report ("Version:    " + $_.DriverVersion)
  Add-Content $report ("DriverDate: " + $_.DriverDate)
  Add-Content $report ""
}

Write-Section $report "Monitors"
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Screen]::AllScreens | ForEach-Object {
  Add-Content $report ("Name:    " + $_.DeviceName)
  Add-Content $report ("Bounds:  " + $_.Bounds.ToString())
  Add-Content $report ("Primary: " + $_.Primary)
  Add-Content $report ""
}

Write-Section $report "Event Viewer (Display / nvlddmkm / amdkmdag / ID 4101)"
$start = (Get-Date).AddDays(-$Days)
$events = Get-WinEvent -FilterHashtable @{ LogName = "System"; StartTime = $start } |
  Where-Object {
    $_.Id -eq 4101 -or
    $_.ProviderName -in @("Display", "nvlddmkm", "amdkmdag")
  } |
  Select-Object TimeCreated, Id, ProviderName, LevelDisplayName, Message

$events | Export-Csv -Path (Join-Path $OutDir "display_events.csv") -NoTypeInformation
Add-Content $report ("Events found: " + $events.Count)
Add-Content $report ("Saved: " + (Join-Path $OutDir "display_events.csv"))

Write-Section $report "Running Overlays/Tools"
$overlayPatterns = @(
  "discord", "steam", "geforce", "nvcontainer", "rtss", "afterburner",
  "radeonsoftware", "amdsoftware", "overwolf", "obs", "gamebar"
)
$procs = Get-Process | Where-Object {
  $name = $_.ProcessName.ToLower()
  $overlayPatterns | ForEach-Object { if ($name -like "*$_*") { $true } } | Where-Object { $_ } | Select-Object -First 1
} | Select-Object ProcessName, Id
$procs | Export-Csv -Path (Join-Path $OutDir "overlays_running.csv") -NoTypeInformation
Add-Content $report ("Running overlay processes: " + $procs.Count)
Add-Content $report ("Saved: " + (Join-Path $OutDir "overlays_running.csv"))

Write-Section $report "Tarkov Logs"
$crashDir = Join-Path $env:LOCALAPPDATA "Temp\\Battlestate Games\\EscapeFromTarkov\\Crashes"
if (Test-Path $crashDir) {
  Copy-Item -Recurse -Force $crashDir (Join-Path $OutDir "Crashes")
  Add-Content $report ("Copied: " + $crashDir)
} else {
  Add-Content $report ("Missing: " + $crashDir)
}

$launcherDir = Join-Path $env:LOCALAPPDATA "Battlestate Games\\BsgLauncher\\Logs"
if (Test-Path $launcherDir) {
  Copy-Item -Recurse -Force $launcherDir (Join-Path $OutDir "LauncherLogs")
  Add-Content $report ("Copied: " + $launcherDir)
} else {
  Add-Content $report ("Missing: " + $launcherDir)
}

if ($IncludeDxDiag) {
  Write-Section $report "DxDiag"
  $dx = Join-Path $OutDir "dxdiag.txt"
  Start-Process -FilePath "dxdiag.exe" -ArgumentList "/t `"$dx`"" -Wait
  Add-Content $report ("Saved: " + $dx)
}

Write-Section $report "Done"
Add-Content $report ("Output folder: " + $OutDir)

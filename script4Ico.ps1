# =========================================================================
# CONFIGURATION
# Script's Tuned polling interval keeps CPU, RAM, and battery usage negligible while running quietly in the background.
# =========================================================================
$WatchFolder = "[Place your Main Folder path]"
$IconsFolder = "Icons folder"
$StateFile   = "C\....icon_index.txt"
# =========================================================================

$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }

$ExcludedDirs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
[void]$ExcludedDirs.Add($WatchFolder.TrimEnd('\'))
[void]$ExcludedDirs.Add($IconsFolder.TrimEnd('\'))
[void]$ExcludedDirs.Add((Split-Path -Parent $IconsFolder).TrimEnd('\'))
if ($ScriptDir) { [void]$ExcludedDirs.Add($ScriptDir.TrimEnd('\')) }

if (!(Test-Path -LiteralPath $WatchFolder)) { New-Item -ItemType Directory -Path $WatchFolder -Force | Out-Null }
if (!(Test-Path -LiteralPath $IconsFolder)) { New-Item -ItemType Directory -Path $IconsFolder -Force | Out-Null }
$StateDir = Split-Path -Parent $StateFile
if ($StateDir -and !(Test-Path -LiteralPath $StateDir)) { New-Item -ItemType Directory -Path $StateDir -Force | Out-Null }

# Native Windows Shell API (guarded so re-runs in the same terminal won't fail)
if (-not ("ShellNotify" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class ShellNotify {
    [DllImport("shell32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
"@
}

function Test-ValidIco {
    param ([string]$FilePath)
    $fs = $null
    try {
        # Open shared and read ONLY the 4-byte ICO signature (00 00 01 00)
        $fs = New-Object System.IO.FileStream(
            $FilePath,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::ReadWrite
        )
        if ($fs.Length -le 6) { return $false }
        $header = New-Object byte[] 4
        $read = $fs.Read($header, 0, 4)
        return ($read -eq 4 -and $header[0] -eq 0 -and $header[1] -eq 0 -and $header[2] -eq 1 -and $header[3] -eq 0)
    } catch {
        return $false
    } finally {
        if ($null -ne $fs) { $fs.Dispose() }
    }
}

function Get-ValidIconList {
    param ([switch]$WarnInvalid)
    $Valid = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    $All = @(Get-ChildItem -LiteralPath $IconsFolder -Filter "*.ico" -File -ErrorAction SilentlyContinue | Sort-Object CreationTime, Name)
    foreach ($f in $All) {
        if (Test-ValidIco $f.FullName) {
            [void]$Valid.Add($f)
        } elseif ($WarnInvalid) {
            Write-Host "[WARNING] '$($f.Name)' is NOT a real .ico file and will be skipped." -ForegroundColor Red
        }
    }
    return ,$Valid.ToArray()
}

function Invoke-ShellRefresh {
    param ([string]$PathToRefresh)
    if ([string]::IsNullOrWhiteSpace($PathToRefresh)) { return }
    $Ptr = [System.Runtime.InteropServices.Marshal]::StringToHGlobalAuto($PathToRefresh)
    try {
        [ShellNotify]::SHChangeNotify(0x00002000, 0x0005, $Ptr, [IntPtr]::Zero) # SHCNE_UPDATEITEM | SHCNF_PATHW
        [ShellNotify]::SHChangeNotify(0x00001000, 0x0005, $Ptr, [IntPtr]::Zero) # SHCNE_UPDATEDIR  | SHCNF_PATHW
    } finally {
        [System.Runtime.InteropServices.Marshal]::FreeHGlobal($Ptr)
    }
}

function Apply-FolderIcon {
    param ([string]$TargetFolder, [string]$IconPath)

    $DesktopIni = Join-Path $TargetFolder "desktop.ini"
    $IniText = "[.ShellClassInfo]`r`nIconResource=$IconPath,0`r`n[ViewState]`r`nMode=`r`nVid=`r`nFolderType=Generic`r`n"

    # UTF-16 LE with BOM preserves Unicode/Gujarati icon filenames in Windows desktop.ini
    [System.IO.File]::WriteAllText($DesktopIni, $IniText, [System.Text.Encoding]::Unicode)

    # Set Hidden + System + Archive on desktop.ini
    $IniAttrs = [System.IO.FileAttributes]::Hidden -bor [System.IO.FileAttributes]::System -bor [System.IO.FileAttributes]::Archive
    [System.IO.File]::SetAttributes($DesktopIni, $IniAttrs)

    # Set ReadOnly on the folder (triggers Explorer to read desktop.ini)
    $DirAttrs = [System.IO.File]::GetAttributes($TargetFolder)
    [System.IO.File]::SetAttributes($TargetFolder, ($DirAttrs -bor [System.IO.FileAttributes]::ReadOnly))

    Invoke-ShellRefresh -PathToRefresh $TargetFolder
}

function Sync-Folders {
    $AnyAssigned = $false
    $AnyLocked   = $false

    if ($script:ValidIcons.Count -eq 0) { return $false }

    foreach ($DirPath in [System.IO.Directory]::GetDirectories($WatchFolder)) {
        if ($ExcludedDirs.Contains($DirPath.TrimEnd('\'))) { continue }

        $DesktopIni = Join-Path $DirPath "desktop.ini"
        if ([System.IO.File]::Exists($DesktopIni)) { continue }

        try {
            $NextIndex  = $script:CurrentIndex % $script:ValidIcons.Count
            $ChosenIcon = $script:ValidIcons[$NextIndex]

            Apply-FolderIcon -TargetFolder $DirPath -IconPath $ChosenIcon.FullName
            $script:CurrentIndex = ($NextIndex + 1) % $script:ValidIcons.Count
            $AnyAssigned = $true

            Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Assigned '$($ChosenIcon.Name)' -> '$([System.IO.Path]::GetFileName($DirPath))'" -ForegroundColor Green
        } catch {
            $AnyLocked = $true
        }
    }

    if ($AnyAssigned) {
        try { Set-Content -LiteralPath $StateFile -Value $script:CurrentIndex -Force } catch {}
        Invoke-ShellRefresh -PathToRefresh $WatchFolder
    }

    return $AnyLocked
}

function Sync-FoldersWithRetry {
    for ($Attempt = 1; $Attempt -le 3; $Attempt++) {
        $HasLocked = Sync-Folders
        if (-not $HasLocked) { break }
        Start-Sleep -Milliseconds 500
    }
}

# =========================================================================
# STARTUP STATE & KERNEL EVENT WATCHERS
# =========================================================================
$script:CurrentIndex = 0
if ([System.IO.File]::Exists($StateFile)) {
    try {
        $Raw = ([System.IO.File]::ReadAllText($StateFile)).Trim()
        $Parsed = 0
        if ([int]::TryParse($Raw, [ref]$Parsed) -and $Parsed -ge 0) {
            $script:CurrentIndex = $Parsed
        }
    } catch {}
}

$EventIds = @(
    "FolderCreated", "FolderRenamed", "FolderError",
    "IconCreated", "IconDeleted", "IconRenamed", "IconChanged"
)

# Watcher 1: Only direct subfolder create/rename in Working_project
$FolderWatcher = New-Object System.IO.FileSystemWatcher
$FolderWatcher.Path                  = $WatchFolder
$FolderWatcher.Filter                = "*"
$FolderWatcher.IncludeSubdirectories = $false
$FolderWatcher.NotifyFilter          = [System.IO.NotifyFilters]::DirectoryName

# Watcher 2: Only *.ico changes inside \icons (ignores icon_index.txt)
$IconWatcher = New-Object System.IO.FileSystemWatcher
$IconWatcher.Path                  = $IconsFolder
$IconWatcher.Filter                = "*.ico"
$IconWatcher.IncludeSubdirectories = $false
$IconWatcher.NotifyFilter          = [System.IO.NotifyFilters]::FileName -bor [System.IO.NotifyFilters]::LastWrite

try {
    # Arm watchers BEFORE initial scan so nothing created during startup is missed
    Register-ObjectEvent -InputObject $FolderWatcher -EventName Created -SourceIdentifier "FolderCreated" | Out-Null
    Register-ObjectEvent -InputObject $FolderWatcher -EventName Renamed -SourceIdentifier "FolderRenamed" | Out-Null
    Register-ObjectEvent -InputObject $FolderWatcher -EventName Error   -SourceIdentifier "FolderError"   | Out-Null

    Register-ObjectEvent -InputObject $IconWatcher -EventName Created -SourceIdentifier "IconCreated" | Out-Null
    Register-ObjectEvent -InputObject $IconWatcher -EventName Deleted -SourceIdentifier "IconDeleted" | Out-Null
    Register-ObjectEvent -InputObject $IconWatcher -EventName Renamed -SourceIdentifier "IconRenamed" | Out-Null
    Register-ObjectEvent -InputObject $IconWatcher -EventName Changed -SourceIdentifier "IconChanged" | Out-Null

    $FolderWatcher.EnableRaisingEvents = $true
    $IconWatcher.EnableRaisingEvents   = $true

    Write-Host "=========================================================" -ForegroundColor Cyan
    Write-Host "Event-driven watcher active (zero-polling idle)" -ForegroundColor Green
    Write-Host "Watching: $WatchFolder" -ForegroundColor Green
    Write-Host "Icons:    $IconsFolder" -ForegroundColor Yellow

    # One-time startup icon cache load & catch-up scan
    $script:ValidIcons = Get-ValidIconList -WarnInvalid
    Write-Host "Loaded $($script:ValidIcons.Count) valid icons (next index: $script:CurrentIndex)." -ForegroundColor Yellow
    Write-Host "=========================================================" -ForegroundColor Cyan

    if ($script:ValidIcons.Count -gt 0) {
        Sync-FoldersWithRetry
    }

    # Main idle loop: blocks at OS level (~0% CPU) until a relevant event fires
    while ($true) {
        [void](Wait-Event)

        # Coalesce burst events (bulk pastes, Explorer create+rename, copying icons)
        Start-Sleep -Milliseconds 400

        $ReloadIcons  = $false
        $CheckFolders = $false

        $Events = @(Get-Event)
        foreach ($Evt in $Events) {
            switch ($Evt.SourceIdentifier) {
                "IconCreated"   { $ReloadIcons  = $true }
                "IconDeleted"   { $ReloadIcons  = $true }
                "IconRenamed"   { $ReloadIcons  = $true }
                "IconChanged"   { $ReloadIcons  = $true }
                "FolderCreated" { $CheckFolders = $true }
                "FolderRenamed" { $CheckFolders = $true }
                "FolderError"   { $CheckFolders = $true }
            }
            Remove-Event -EventIdentifier $Evt.EventIdentifier -ErrorAction SilentlyContinue
        }

        if ($ReloadIcons) {
            $script:ValidIcons = Get-ValidIconList -WarnInvalid
            Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Icon cache refreshed ($($script:ValidIcons.Count) valid icons)." -ForegroundColor Yellow
        }

        if ($CheckFolders -and $script:ValidIcons.Count -gt 0) {
            Sync-FoldersWithRetry
        }
    }
} finally {
    # Clean teardown so no watcher handles or queued events leak
    $FolderWatcher.EnableRaisingEvents = $false
    $IconWatcher.EnableRaisingEvents   = $false
    foreach ($Id in $EventIds) {
        Unregister-Event -SourceIdentifier $Id -ErrorAction SilentlyContinue
    }
    Get-Event | Remove-Event -ErrorAction SilentlyContinue
    $FolderWatcher.Dispose()
    $IconWatcher.Dispose()
}

# Installs Maker File Sweeper for the current Windows user. No administrator rights needed.
param([string]$Source = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'

$appSrc   = Join-Path $Source 'app'
$dest     = Join-Path $env:LOCALAPPDATA 'Programs\MakerSweeper'
$toolsDir = Join-Path $env:LOCALAPPDATA 'MakerTools'
$startup  = [Environment]::GetFolderPath('Startup')
$maker    = 'C:\Maker'

Write-Host ''
Write-Host '=== Maker File Sweeper setup ===' -ForegroundColor Cyan

# 1. program files
New-Item -ItemType Directory -Path $dest -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $appSrc 'MakerSweeper.ps1') -Destination $dest -Force
Copy-Item -LiteralPath (Join-Path $appSrc 'Maker File Sweeper.cmd') -Destination $dest -Force
Get-ChildItem -LiteralPath $dest -File | Unblock-File
Write-Host "Program installed in $dest"

# 2. the Maker folder structure (existing folders and files are left alone)
foreach ($sub in @('00_Inbox', '01_Projects', '02_Library', '03_Machine-Settings', '99_Archive')) {
    New-Item -ItemType Directory -Path (Join-Path $maker $sub) -Force | Out-Null
}
Write-Host "Folder structure ready in $maker"

# 3. shortcuts on the Desktop and in the Start menu
$ws = New-Object -ComObject WScript.Shell
foreach ($folder in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {
    $lnk = $ws.CreateShortcut((Join-Path $folder 'Maker File Sweeper.lnk'))
    $lnk.TargetPath = 'powershell.exe'
    $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$dest\MakerSweeper.ps1`""
    $lnk.WorkingDirectory = $dest
    $lnk.IconLocation = "$env:SystemRoot\System32\shell32.dll,3"
    $lnk.Description = 'Find, preview and organize maker files into C:\Maker'
    $lnk.Save()
}
Write-Host 'Shortcuts added to the Desktop and Start menu'

# 4. optional helper: new project folders get Design/Laser/Print/CNC/Photos automatically
Write-Host ''
Write-Host 'Optional: the Project Folders helper runs quietly in the background and gives every new'
Write-Host 'folder in C:\Maker\01_Projects the subfolders Design, Laser, Print, CNC and Photos.'
Write-Host 'If you sync C:\Maker between several PCs, install the helper on ONE of them only.'
$ans = Read-Host 'Install the helper on this PC? (Y/N)'
if ($ans -match '^[Yy]') {
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $appSrc 'MakerProjectFolders.ps1') -Destination $toolsDir -Force
    Copy-Item -LiteralPath (Join-Path $appSrc 'Start-MakerProjectFolders.vbs') -Destination $startup -Force
    Get-ChildItem -LiteralPath $toolsDir -File | Unblock-File
    Unblock-File -LiteralPath (Join-Path $startup 'Start-MakerProjectFolders.vbs')
    Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + (Join-Path $startup 'Start-MakerProjectFolders.vbs') + '"')
    Write-Host 'Helper installed and running (it also starts each time you sign in).'
} else {
    Write-Host 'Helper skipped. You can run this installer again later to add it.'
}

Write-Host ''
Write-Host 'All done. Open "Maker File Sweeper" from your Desktop or Start menu.' -ForegroundColor Green

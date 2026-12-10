# Removes Maker File Sweeper and the Project Folders helper. Your C:\Maker folder and files are NOT touched.
$dest     = Join-Path $env:LOCALAPPDATA 'Programs\MakerSweeper'
$toolsDir = Join-Path $env:LOCALAPPDATA 'MakerTools'
$startup  = [Environment]::GetFolderPath('Startup')

Write-Host ''
Write-Host '=== Remove Maker File Sweeper ===' -ForegroundColor Cyan
Write-Host 'Your C:\Maker folder and everything in it will be left exactly as it is.'
$ans = Read-Host 'Remove the program? (Y/N)'
if ($ans -notmatch '^[Yy]') { Write-Host 'Nothing changed.'; return }

# stop the background helper if it is running
Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*MakerProjectFolders.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

foreach ($f in @(
    (Join-Path ([Environment]::GetFolderPath('Desktop'))  'Maker File Sweeper.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Programs')) 'Maker File Sweeper.lnk'),
    (Join-Path $startup 'Start-MakerProjectFolders.vbs'))) {
    if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force }
}
foreach ($d in @($dest, $toolsDir)) {
    if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
}
Write-Host 'Maker File Sweeper has been removed.' -ForegroundColor Green

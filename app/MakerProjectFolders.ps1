# Maker Project Folders
# Watches C:\Maker\01_Projects. When a project folder has no subfolders yet,
# it adds the standard set: Design, Laser, Print, CNC, Photos.
# Folders you delete later are NOT re-added (it only fills folders with no subfolders at all).

$root    = 'C:\Maker\01_Projects'
$subs    = 'Design','Laser','Print','CNC','Photos'
$logFile = Join-Path $PSScriptRoot 'MakerProjectFolders.log'

# Only one copy may run at a time
$isNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'MakerProjectFolders', [ref]$isNew)
if (-not $isNew) { exit }

while ($true) {
    if (Test-Path -LiteralPath $root) {
        Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notlike '.*' -and              # Syncthing/system folders
            $_.Name -notlike 'New folder*' -and     # still waiting for you to rename it
            $_.Name -notlike '*sync-conflict*'
        } | ForEach-Object {
            $project = $_
            $hasSub = Get-ChildItem -LiteralPath $project.FullName -Directory -Force -ErrorAction SilentlyContinue |
                      Select-Object -First 1
            $age = ((Get-Date) - $project.CreationTime).TotalSeconds
            if (-not $hasSub -and $age -gt 15) {
                foreach ($s in $subs) {
                    New-Item -ItemType Directory -Path (Join-Path $project.FullName $s) -Force | Out-Null
                }
                Add-Content -LiteralPath $logFile -Value ("{0}  Added subfolders to '{1}'" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $project.Name)
            }
        }
    }
    Start-Sleep -Seconds 20
}

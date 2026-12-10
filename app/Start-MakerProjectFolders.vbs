' Starts the Maker Project Folders helper with no window.
Set sh = CreateObject("WScript.Shell")
script = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\MakerTools\MakerProjectFolders.ps1"
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & script & """", 0, False

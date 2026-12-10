@echo off
rem Starts the Maker File Sweeper window (no console window stays open)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0MakerSweeper.ps1"

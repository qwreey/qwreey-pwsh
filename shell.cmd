@echo off
rem Opens qwreey-pwsh in a window of its own: PowerShell 7 if it is installed,
rem Windows PowerShell otherwise. Double-click it, or pin a shortcut to it.
setlocal
set "QP_SHELL=powershell"
where pwsh >nul 2>nul && set "QP_SHELL=pwsh"
start "qwreey-pwsh" %QP_SHELL% -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -NoExit -File "%~dp0profile.ps1"

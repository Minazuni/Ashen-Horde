@echo off
rem Lance le jeu Ashen Horde avec Godot 4 (installe via winget).
setlocal
set "GODOT_DIR=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe"
set "GODOT="
for %%F in ("%GODOT_DIR%\Godot_v4*_win64.exe") do (
  echo %%~nxF | findstr /i "console" >NUL || set "GODOT=%%F"
)
if not defined GODOT (
  echo Godot 4 est introuvable. Installe-le avec cette commande PowerShell :
  echo   winget install --id GodotEngine.GodotEngine --source winget --exact
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0."

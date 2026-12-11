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
rem Importe les ressources ajoutees depuis le dernier lancement (textures du HUD...).
rem Sans cet import, une image neuve manque et le script qui la charge ne demarre pas.
set "GODOT_CONSOLE=%GODOT:_win64.exe=_win64_console.exe%"
if exist "%GODOT_CONSOLE%" "%GODOT_CONSOLE%" --headless --path "%~dp0." --import >NUL 2>&1
start "" "%GODOT%" --path "%~dp0."

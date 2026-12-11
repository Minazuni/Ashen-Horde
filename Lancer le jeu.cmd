@echo off
rem Ashen Horde : met a jour main ou la variante de style courante, puis lance le jeu.
rem Double-cliquer ce fichier. Il ne touche jamais a des changements locaux.
setlocal
chcp 65001 >NUL
cd /d "%~dp0"

set "GODOT_DIR=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe"
set "GODOT=%GODOT_DIR%\Godot_v4.7.2-stable_win64.exe"
set "GODOT_CONSOLE=%GODOT_DIR%\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 est introuvable ici :
  echo   %GODOT%
  echo Installe-le avec cette commande PowerShell :
  echo   winget install --id GodotEngine.GodotEngine --source winget --exact
  goto :fin_erreur
)

where git >NUL 2>&1 || (
  echo Git est introuvable : impossible de recuperer la derniere version.
  goto :fin_erreur
)

rem 1. Main et les deux variantes publiees sont jouables sans changer de branche.
for /f "delims=" %%B in ('git rev-parse --abbrev-ref HEAD') do set "BRANCHE=%%B"
set "BRANCHE_JOUABLE="
if /i "%BRANCHE%"=="main" set "BRANCHE_JOUABLE=1"
if /i "%BRANCHE%"=="codex/style-ancien" set "BRANCHE_JOUABLE=1"
if /i "%BRANCHE%"=="codex/style-cathedrale-cendres" set "BRANCHE_JOUABLE=1"
if not defined BRANCHE_JOUABLE (
  echo Le dossier est sur la branche de travail "%BRANCHE%".
  echo Rien n'a ete modifie. Reviens sur main ^(git switch main^) puis relance.
  goto :fin_erreur
)

rem 2. Aucun changement local sur les fichiers suivis (les fichiers non suivis ne genent pas).
git diff --quiet || goto :changements
git diff --cached --quiet || goto :changements

rem 3. Mise a jour en avance rapide uniquement.
echo Recuperation de la derniere version de %BRANCHE%...
git pull --ff-only origin "%BRANCHE%"
if errorlevel 1 (
  echo.
  echo La mise a jour a echoue ^(reseau, ou historique local different de GitHub^).
  echo Rien n'a ete ecrase. Le jeu n'est pas lance.
  goto :fin_erreur
)
for /f "delims=" %%V in ('git rev-parse --short HEAD') do set "REVISION=%%V"
echo Version locale : %BRANCHE% - %REVISION%

rem 4. Importe les ressources ajoutees depuis le dernier lancement (textures du HUD...).
rem Sans cet import, une image neuve manque et le script qui la charge ne demarre pas.
echo Import des ressources...
if exist "%GODOT_CONSOLE%" "%GODOT_CONSOLE%" --headless --path "%~dp0." --import >NUL 2>&1

echo Lancement d'Ashen Horde...
start "" "%GODOT%" --path "%~dp0."
exit /b 0

:changements
echo Il y a des changements locaux non commites :
git status --short --untracked-files=no
echo.
echo Mise a jour annulee pour ne rien ecraser. Le jeu n'est pas lance.
echo Commite ou mets de cote ces changements ^(git stash^), puis relance.
goto :fin_erreur

:fin_erreur
echo.
pause
exit /b 1

@echo off
setlocal
cd /d "%~dp0"
if not exist project.godot (
  echo Execute IMPORTAR_BASE.bat primeiro.
  exit /b 1
)
where py >nul 2>nul || (echo Instale Python 3 para Windows. & exit /b 1)
set "PACK=%~1"
if not defined PACK set "PACK=%~dp0Tiny Swords (Free Pack).zip"
if not exist "%PACK%" (
  echo Arraste o arquivo ZIP sobre este BAT ou coloque-o na raiz do projeto.
  exit /b 1
)
py -3 tools/import_tiny_swords.py "%PACK%" || exit /b 1
py -3 tools/apply_rts2d_units.py || exit /b 1
py -3 tools/apply_rts2d_world.py || exit /b 1
echo Abra project.godot no Godot 4.6 e teste uma partida.
pause

@echo off
setlocal
cd /d "%~dp0"
set "UPSTREAM=https://github.com/base-games/banners-of-the-eight.git"
set "REV=6d8e8b4b3d0f7923a950fa81b7c7c4443dec9b78"
where git >nul 2>nul || (echo Instale Git para Windows. & exit /b 1)
for /f "delims=" %%i in ('git status --porcelain') do (echo Repositorio com alteracoes locais. Salve-as antes. & exit /b 1)
if exist project.godot (echo Base ja presente. & exit /b 1)
git fetch --no-tags "%UPSTREAM%" %REV% || exit /b 1
git restore --source=%REV% --staged --worktree -- . ":(exclude)README.md" ":(exclude)IMPORTAR_BASE.bat" ":(exclude)docs/ADAPTACAO_2D.md" ":(exclude)tools/import_tiny_swords.py" ":(exclude)tools/apply_rts2d_units.py" ":(exclude)tools/apply_rts2d_world.py" ":(exclude)PREPARAR_2D.bat" ":(exclude).github/workflows/**" || exit /b 1
git show %REV%:README.md > UPSTREAM_README.md || exit /b 1
git add UPSTREAM_README.md || exit /b 1
git commit -m "Import pinned Banners of the Eight baseline" || exit /b 1
echo Base importada localmente. Execute git push origin main para publicar.
pause

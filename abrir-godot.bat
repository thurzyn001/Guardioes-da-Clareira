@echo off
rem Abre Guardiões da Clareira no editor do Godot 4.8 com dois cliques.
rem Procura o Godot instalado via winget; se nao achar, tenta o PATH.
setlocal
cd /d "%~dp0"

set "GODOT="
for /f "delims=" %%G in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\Godot_v4.8-stable_win64.exe" 2^>nul') do set "GODOT=%%G"

if not defined GODOT (
    where godot >nul 2>nul && set "GODOT=godot"
)

if not defined GODOT (
    echo Godot 4.8 nao encontrado.
    echo Instale com: winget install GodotEngine.GodotEngine
    pause
    exit /b 1
)

start "" "%GODOT%" --editor --path "%~dp0."

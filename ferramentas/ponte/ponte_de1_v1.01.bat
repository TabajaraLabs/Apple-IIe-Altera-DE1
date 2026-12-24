@echo off
cd /d "%~dp0"
rem Ponte serial do Apple IIe na DE1 (115200 8N1). Uso: ponte_de1.bat COM9
set P=%1
if "%P%"=="" set /p P=Porta serial (ex. COM9): 
py -3 ponte_serial_v9.py --port %P% --baud 115200 --dir "%~dp0..\.."
pause

@echo off
cd /d "%~dp0"
echo Grava o programa da rede no ESP-01 pela RS-232 da DE1.
echo.
echo 1. Feche a janela da ponte serial.
echo 2. Baixe a chave SW8 da DE1 e suba de novo.
pause
set P=%1
if "%P%"=="" set P=COM9
py -3 -m pip install --quiet --upgrade esptool
py -3 -m esptool --chip esp8266 --port %P% --baud 115200 --before no_reset --after no_reset write_flash -fm dout -fs 512KB 0x0 ap2e_rede_v1.02.bin
if errorlevel 1 (echo. & echo NAO GRAVOU. Confira a SW8, a ponte fechada e os fios TXD, RXD, GPIO0 e RST.) else (echo. & echo Pronto. Agora BAIXE a SW8.)
pause

@echo off
cd /d "%~dp0"
echo Grava o programa da rede no ESP8266 (NodeMCU, D1 mini ou ESP-12) pela USB.
py -3 -m pip install --quiet --upgrade esptool
py -3 -m serial.tools.list_ports
set /p P=Porta do ESP8266 (ex. COM5): 
py -3 -m esptool --chip esp8266 --port %P% --baud 460800 write_flash -fm dio 0x0 ap2e_rede_v1.01.bin
pause

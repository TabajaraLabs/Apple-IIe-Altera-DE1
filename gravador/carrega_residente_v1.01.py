#!/usr/bin/env python3
# manda o gravador residente (gravaflash_v1.01.s) para $1000 e da CALL 4096, pela ponte serial
# monte antes:  ca65 gravador/gravaflash_v1.01.s -o gf.o && ld65 -t none -S 0x1000 -o gravador/residente.bin gf.o
# uso, com o Apple no BASIC:  python3 gravador/carrega_residente_v1.01.py
import os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
b=open(R+'/gravador/residente.bin','rb').read()
os.makedirs(R+'/envio',exist_ok=True)
t='W00F00:00\r\n'+''.join('W%05X:%s\r\n'%(0x1000+i,b[i:i+256].hex().upper()) for i in range(0,len(b),256))+'"CALL 4096\r\n'
open(R+'/envio/tmp_residente.part','w',newline='').write(t); os.rename(R+'/envio/tmp_residente.part',R+'/envio/residente.txt')
print(len(b),'bytes')

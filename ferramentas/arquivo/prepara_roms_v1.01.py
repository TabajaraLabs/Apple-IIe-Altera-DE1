#!/usr/bin/env python3
# Confere as ROMs postas em roms/ e gera o que depende delas:
#   src/appli_rom.vhd, src/menu_font.vhd, gravador/roms/*.mif, gravador/src/(os dois),
#   gravador/sistema.bin e gravador/placas.bin
# uso (na raiz do projeto): python3 ferramentas/prepara_roms_v1.01.py
import hashlib,os,shutil,subprocess,sys
ROMS={ # arquivo: (tamanho, MD5 da copia usada no desenvolvimento)
 'apple2e.bin':(16384,'38063e08c778503fc03ecebb979769e9'),
 'disk2_c600.bin':(256,'2020aa1413ff77fe29353f3ee72dc295'),
 'ssc_341-0065.bin':(2048,'67c0d61ab0911183faf05270f881a97e'),
 'prograppler_2.1.bin':(32768,'9946320621b9da8d9ca6309b41423946'),
 'pcpi_original_v1.01.bin':(2048,'ea02b3b223db5754909f6ab215c15d0a'),
 'keyboard.mif':(None,'8c66241e11e2ce3df3e21453b1e04535'),
 'video.mif':(None,'a4bf3b6848d4e42faae76ed151ffb559')}
falta=0
for f,(t,m) in ROMS.items():
    p='roms/'+f
    if not os.path.exists(p): print('FALTA    ',p); falta=1; continue
    b=open(p,'rb').read()
    if t and len(b)!=t: print('TAMANHO  ',p,len(b),'(esperado %d)'%t); falta=1
    else: print('ok       ' if hashlib.md5(b).hexdigest()==m else 'DIFERENTE',p)
if falta: sys.exit('Complete a pasta roms/ (veja roms/LEIA-ME.md).')
for s in ('gera_rom_applicard_v1.02.py','gera_menu_font_v1.01.py'): subprocess.check_call([sys.executable,'ferramentas/'+s])
b=open('roms/apple2e.bin','rb').read()
open('roms/apple2e.mif','w').write('DEPTH = 16384;\nWIDTH = 8;\nADDRESS_RADIX = HEX;\nDATA_RADIX = HEX;\nCONTENT BEGIN\n'+''.join('%04X : %02X;\n'%x for x in enumerate(b))+'END;\n')
os.makedirs('gravador/roms',exist_ok=True)
for f in ('apple2e.mif','keyboard.mif','video.mif'): shutil.copy('roms/'+f,'gravador/roms/'+f)
for f in ('appli_rom.vhd','menu_font.vhd'): shutil.copy('src/'+f,'gravador/src/'+f)
subprocess.check_call([sys.executable,'gravador/monta_sistema_v1.02.py'])
print('Pronto. Compile quartus/apple2e_de1.qpf.')

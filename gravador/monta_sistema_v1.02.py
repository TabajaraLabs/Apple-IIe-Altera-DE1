#!/usr/bin/env python3
# monta as partes da flash com as ROMs (sistema.bin 000000-0080FF, placas.bin 010000-0188FF): rodar na pasta do projeto
import re,glob,os
s=bytearray(b'\xff'*0x8100)
def poe(a,b): s[a:a+len(b)]=b
poe(0,open('roms/apple2e.bin','rb').read())
g=open('roms/prograppler_2.1.bin','rb').read(); r=open('roms/ssc_341-0065.bin','rb').read(); m=open('sd/mouse5_c800.bin','rb').read()
poe(0x4100,r[0x700:0x800]); poe(0x4200,g[:256]); poe(0x4500,open('sd/mouse5_c500.bin','rb').read())
open('gravador/placas.bin','wb').write(g+r+m)
poe(0x4600,open('roms/disk2_c600.bin','rb').read())
poe(0x4700,open('sd/slot7_c700.bin','rb').read())
poe(0x5800,open('sd/slot7_c800.bin','rb').read())
poe(0x6000,open('sd/slot7_partida.bin','rb').read())
poe(0x8000,bytes(256))
for f in sorted(glob.glob('gravador/discos/*_*.*')):
    n,r=os.path.basename(f).split('_',1); n=int(n); b,e=r.upper().split('.')
    op=0xD0|(0x20 if e=='PO' else 0)          # disquete, flash, protegido
    poe(0x8000+16*(n-1),(b.ljust(8)[:8]+e.ljust(3)[:3]).encode()+bytes([op,n,0,0,0]))
open('gravador/sistema.bin','wb').write(s); print(len(s))

#!/usr/bin/env python3
# Prepara as ROMs do projeto.  Jogue os seus dumps em roms/ com QUALQUER nome
# (.bin, .rom, .mif, dentro de .zip ou em subpastas) e rode, na raiz do projeto:
#     python3 ferramentas/prepara_roms_v1.02.py
# O programa reconhece cada ROM pelo conteudo, junta as duas metades da ROM do IIe,
# desembaralha a EPROM da Pro Grappler e grava os arquivos com os nomes certos.
# Nada e apagado, e um arquivo que ja tenha o nome certo nunca e trocado.
# Depois gera: src/appli_rom.vhd, src/menu_font.vhd, gravador/roms/*.mif,
# gravador/src/(os dois), gravador/sistema.bin e gravador/placas.bin
import hashlib,os,re,shutil,subprocess,sys,zipfile
sys.stdout.reconfigure(line_buffering=True)
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
h=lambda b:hashlib.md5(bytes(b)).hexdigest()

# pecas: MD5 do conteudo -> (peca, tamanho, descricao)
PECAS={
 '38063e08c778503fc03ecebb979769e9':('iie',16384,'Apple IIe Enhanced, 16 KB'),
 '6b11018a14668a7e3904319d2097dddc':('cd',8192,'Apple IIe Enhanced CD, 342-0304'),
 '6ac9338f6972eea01604f90d9a581f18':('ef',8192,'Apple IIe Enhanced EF, 342-0303'),
 '331f3193947cce1d90f052d85c46ea95':('teclado',2048,'teclado do IIe, 341-0150'),
 'adedf4e4c2791323470ab40503fd6ae2':('video',4096,'video do IIe Enhanced, 342-0273'),
 '2020aa1413ff77fe29353f3ee72dc295':('disk2',256,'boot do Disk II'),
 '67c0d61ab0911183faf05270f881a97e':('ssc',2048,'Super Serial Card, 341-0065'),
 '9946320621b9da8d9ca6309b41423946':('pg',32768,'Pro Grappler 2.1, desembaralhada'),
 'f16403d2c24d5a6120e7cbf48a5f1546':('pgcru',32768,'Pro Grappler 2.1, dump direto da EPROM'),
 'ea02b3b223db5754909f6ab215c15d0a':('pcpi',2048,'Appli-Card da PCPI')}
TAM=sorted({t for _,t,_ in PECAS.values()},reverse=True)
# arquivo final -> (peca, tamanho, o que falta se nao achar)
FINAL={
 'apple2e.bin':('iie',16384,'ROM do Apple IIe Enhanced (uma de 16 KB, ou as duas de 8 KB: 342-0304 e 342-0303)'),
 'disk2_c600.bin':('disk2',256,'ROM de boot do Disk II, 16 setores (256 bytes)'),
 'ssc_341-0065.bin':('ssc',2048,'ROM da Super Serial Card (2 KB)'),
 'prograppler_2.1.bin':('pg',32768,'EPROM da Pro Grappler 2.1 (32 KB)'),
 'pcpi_original_v1.01.bin':('pcpi',2048,'ROM da Appli-Card (2 KB)'),
 'keyboard.mif':('teclado',2048,'ROM do teclado do IIe, 341-0150 (2 KB)'),
 'video.mif':('video',4096,'ROM de video do IIe Enhanced, 342-0273 (4 KB)')}

def le_mif(t):
    d={}
    for l in t.split('BEGIN',1)[-1].split(';'):
        m=re.match(r'\s*([0-9A-Fa-f]+)\s*:\s*([0-9A-Fa-f\s]+)$',l)
        if m:
            for i,v in enumerate(m[2].split()): d[int(m[1],16)+i]=int(v,16)&255
    return bytes(d.get(i,0) for i in range(max(d)+1)) if d and max(d)<65536 else b''

def faz_mif(b):
    return 'DEPTH = %d;\nWIDTH = 8;\nADDRESS_RADIX = HEX;\nDATA_RADIX = HEX;\nCONTENT BEGIN\n'%len(b)+''.join('%04X : %02X;\n'%x for x in enumerate(b))+'END;\n'

def dados(nome,b): return le_mif(b.decode('latin-1')) if nome.lower().endswith('.mif') else b

def desembaralha(r):      # a placa troca A2-A3, A6-A7, A12-A14 em roda e D3-D4
    P=[0,1,3,2,4,5,7,6,8,9,10,11,13,14,12]; o=bytearray(32768)
    for a in range(32768):
        v=r[sum(1<<P[k] for k in range(15) if a>>k&1)]
        o[a]=(v&0xE7)|((v&8)<<1)|((v&16)>>1)
    return bytes(o)

def arquivos():
    for d,ds,fs in os.walk('roms'):
        ds.sort()
        for f in sorted(fs):
            p=os.path.join(d,f).replace('\\','/')
            if f.lower().endswith(('.md','.pdf','.txt')): continue
            if f.lower().endswith('.zip'):
                try:
                    with zipfile.ZipFile(p) as z:
                        for i in z.infolist():
                            if not i.is_dir() and i.file_size<=1<<20: yield p+' > '+i.filename,z.read(i)
                except Exception as e: print('nao abri',p,'(%s)'%e)
            elif os.path.getsize(p)<=1<<20:
                with open(p,'rb') as x: yield p,x.read()

achei={}; mudos=[]
for nome,b in arquivos():
    b=dados(nome,b); n=0; usados=[]
    for t in TAM:                                    # as pecas maiores primeiro
        for o in range(0,len(b)-t+1,min(t,2048)):
            if any(i<o+t and o<f for i,f in usados): continue
            k=PECAS.get(h(b[o:o+t]))
            if k and k[1]==t:
                usados.append((o,o+t)); n+=1
                if k[0] not in achei:
                    achei[k[0]]=b[o:o+t]; print('achei     %-42s em %s%s'%(k[2],nome,' (posicao $%X)'%o if o else ''))
    if not n: mudos.append(nome)

if 'cd' in achei and 'ef' in achei and 'iie' not in achei: achei['iie']=achei['cd']+achei['ef']
if 'pgcru' in achei and 'pg' not in achei: achei['pg']=desembaralha(achei['pgcru'])
falta=[]
for f,(peca,t,txt) in FINAL.items():
    p='roms/'+f
    if os.path.exists(p):                            # a escolha do usuario vale, mesmo se for outra versao
        with open(p,'rb') as x: b=dados(f,x.read())
        if len(b)!=t: sys.exit('%s tem %d bytes, e deveria ter %d. Tire ou troque esse arquivo.'%(p,len(b),t))
        if PECAS.get(h(b),('',))[0]!=peca: print('ATENCAO   %s e de uma versao que eu nao conheco; vou usar assim mesmo'%p)
        if p in mudos: mudos.remove(p)
    elif peca in achei:
        b=achei[peca]
        if f.endswith('.mif'):
            with open(p,'w') as x: x.write(faz_mif(b))
        else:
            with open(p,'wb') as x: x.write(b)
        print('gravei    '+p)
    else: falta.append((f,txt))
for m in mudos:
    if m!='roms/apple2e.mif': print('ignorado  '+m+' (nao reconheci)')
if falta:
    print('\nFalta:')
    for f,t in falta: print('  - '+t)
    sys.exit('\nPonha os dumps em roms/ com qualquer nome e rode de novo.\nSe a sua ROM for de outra versao, de a ela o nome certo (tabela em roms/LEIA-ME.md).')

for s in ('gera_rom_applicard_v1.02.py','gera_menu_font_v1.01.py'): subprocess.check_call([sys.executable,'ferramentas/'+s])
with open('roms/apple2e.bin','rb') as x: b=x.read()
with open('roms/apple2e.mif','w') as x: x.write(faz_mif(b))
os.makedirs('gravador/roms',exist_ok=True)
for f in ('apple2e.mif','keyboard.mif','video.mif'): shutil.copyfile('roms/'+f,'gravador/roms/'+f)
for f in ('appli_rom.vhd','menu_font.vhd'): shutil.copyfile('src/'+f,'gravador/src/'+f)
subprocess.check_call([sys.executable,'gravador/monta_sistema_v1.02.py'])
print('\nPronto. Compile quartus/apple2e_de1.qpf.')

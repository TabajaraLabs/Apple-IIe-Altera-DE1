# Testa o slot 7 no py65 com cartao SD/FAT32 e flash simulados - v1.13
import sys, struct, random
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory
rom = open('slot7_c800.bin','rb').read(); pag = open('slot7_c700.bin','rb').read()
fl = bytearray(b'\xff'*0x10000); q = open('slot7_partida.bin','rb').read(); fl[0x6000:0x6000+len(q)] = q
fl[0x8000:0x8100] = bytes(256)
fl[0x8000:0x8010] = b'STARCPM1PO \xf0\x01\0\0\0'; fl[0x8020:0x8030] = b'MOCKING1DSK\xd0\x05\0\0\0'

def mkfs(hc=True, mbr=True, spc=64, sizes=(33553920, 8*1024*1024), frag=False, names=(b'DISCO1  HDV', b'DISCO2  IMG')):
    part = 8192 if mbr else 0
    res, nf = 100, 2
    fsz = 954
    d = {}
    def put(l, b): d[l] = bytes(b)
    if mbr:
        m = bytearray(512); m[0x1BE+4]=0x0B; m[0x1C6:0x1CA]=struct.pack('<I',part); m[510:512]=b'\x55\xAA'; put(0,m)
    v = bytearray(512); v[0:3]=b'\xEB\x58\x90'; struct.pack_into('<HBHB',v,11,512,spc,res,nf)
    struct.pack_into('<I',v,0x43,0x12345678); struct.pack_into('<I',v,0x24,fsz); struct.pack_into('<I',v,0x2C,2); v[510:512]=b'\x55\xAA'; put(part,v)
    fat0 = part+res; data = fat0+nf*fsz
    fat = {0:0x0FFFFFF8, 1:0x0FFFFFFF, 2:(3 if spc==1 else 0x0FFFFFFF), 3:0x0FFFFFFF}   # raiz com 2 clusters se spc=1
    nxt = 4; files = []
    for n, sz in zip(names, sizes):
        k = (sz + spc*512 - 1)//(spc*512); ch = list(range(nxt, nxt+k)); nxt += k
        if frag and k > 3: ch[k//2:] = [c+5 for c in ch[k//2:]]; nxt += 5
        for i,c in enumerate(ch): fat[c] = ch[i+1] if i+1 < k else 0x0FFFFFFF
        files.append((n, ch[0], sz))
    for c,val in fat.items():
        s = fat0 + c//128
        b = bytearray(d.get(s, bytes(512))); struct.pack_into('<I', b, (c%128)*4, val); put(s,b)
    root = bytearray(512*max(2,(len(names)+19+16)//16)); e = 0
    def ent(name, attr, cl, sz):
        nonlocal e
        root[e:e+11]=name; root[e+11]=attr; struct.pack_into('<H',root,e+20,cl>>16); struct.pack_into('<HI',root,e+26,cl&0xFFFF,sz); e+=32
    ent(b'APPLEII_DE1', 8, 0, 0)
    ent(b'ASystemVolu', 0x0F, 0, 0); ent(b'SYSTEM~1   ', 0x16, 3, 0)
    for i in range(16): ent(b'\xE5ISCO1  HDV', 0x20, 9, 512)   # apagados: empurra para o 2o setor
    for n,cl,sz in files: ent(n, 0x21 if n[:2]==b'RO' else 0x20, cl, sz)
    put(data, root[:512])
    for i in range(512,len(root),512): put(data+i//512, root[i:i+512])
    start = [data + (cl-2)*spc for n,cl,sz in files]
    return d, start

class M:
    def __init__(s, disk, hc, sw=0):
        s.disk=disk; s.hc=hc; s.sw=sw; s.stale=0; s.wr=None; s.busy=0; s.wbad=False; s.n=0; s.tab=bytearray(512); s.fa=0; s.s6=0; s.hcr=0; s.ej=0; s.ini=0; s.na=0; s.cmd=bytearray(); s.out=[]; s.rx=0xFF; s.cs=0; s.n41=0; s.leds=[]; s.txt=''; s.reads=0
        mem = s.mem = ObservableMemory()
        mem.subscribe_to_write([0xC0F0], lambda a,v: setattr(s,'rx',s.byte(v)))
        mem.subscribe_to_write([0xC0F1], lambda a,v: setattr(s,'cs',v&1))
        mem.subscribe_to_write([0xC0F4], lambda a,v: s.leds.append(v))
        mem.subscribe_to_read([0xC0F0], lambda a: s.rx)
        mem.subscribe_to_read([0xC0F1], lambda a: 0)
        mem.subscribe_to_read([0xC0F3], lambda a: s.sw)
        mem.subscribe_to_write([0xC0F5], lambda a,v: setattr(s,'n',v))
        mem.subscribe_to_write([0xC0F6], lambda a,v: setattr(s,'na',v*16))
        def nch(a,v): s.tab[s.na&511]=v; s.na+=1
        def adr(a,v): k=8*(a-0xC0F8); s.fa = s.fa & ~(255<<k) | v<<k
        def lefl(a): v=fl[s.fa]; s.fa+=1; return v
        mem.subscribe_to_write([0xC0F8,0xC0F9,0xC0FA], adr); mem.subscribe_to_read([0xC0FB], lefl)
        mem.subscribe_to_read([0xC0FD], lambda a: s.s6)
        def cmdw(a,v):
            if v&1: s.ej+=1
            if v&2: s.s6=0
        mem.subscribe_to_write([0xC0FD], cmdw); mem.subscribe_to_write([0xC0FE], lambda a,v: setattr(s,'hcr',v&1))
        mem.subscribe_to_write([0xC0F3], lambda a,v: setattr(s,'ini',s.ini+1))
        mem.subscribe_to_write([0xC0F7], nch)
        def seq(a):
            r = s.rx; s.rx = s.byte(0xFF); return r
        mem.subscribe_to_read([0xC0F2], seq)
        for i,b in enumerate(rom[:0x700]): mem[0xC800+i]=b
        for i,b in enumerate(pag): mem[0xC700+i]=b
        # como no circuito: so $CF00-$CF7F e RAM na area do cartao
        def so_rom(a,v): raise SystemExit('FALHOU gravou fora da RAM do cartao: %04X' % a)
        mem.subscribe_to_write(list(range(0xC700,0xC800))+list(range(0xC800,0xCF00))+list(range(0xCF80,0xD000)), so_rom)
        for a in (0xFB2F,0xFC58,0xFE93,0xFE89,0xFDED): mem[a]=0x60
    def byte(s,b):
        if not s.cs: return 0xFF
        if s.busy and not s.out: s.busy-=1; return 0x00
        if s.wr is not None and not s.out:       # recebendo um bloco
            lba,buf = s.wr
            if not buf and b!=0xFE: return 0xFF
            buf.append(b)
            if len(buf)==515:
                if not s.wbad: s.disk[lba]=bytes(buf[1:513])
                s.out=[0xED if s.wbad else 0xE5]; s.busy=0 if s.wbad else 40; s.wr=None
            return 0xFF
        if s.stale: s.stale-=1; return 0x00     # leitura cortada: entrega o resto e ignora comandos
        if s.cmd or (not s.out and (b&0xC0)==0x40):
            s.cmd.append(b)
            if len(s.cmd)<6: return 0xFF
            c,arg = s.cmd[0]&0x3F, int.from_bytes(s.cmd[1:5],'big'); s.cmd=bytearray(); o=[0xFF]
            if c==0: o+=[1]
            elif c==8: o+=[1,0,0,1,0xAA]
            elif c==55: o+=[1]
            elif c==41: s.n41+=1; o+=[0 if s.n41>3 else 1]
            elif c==58: o+=[0,0xC0 if s.hc else 0x80,0xFF,0x80,0]
            elif c==16: o+=[0]
            elif c==24:
                s.wr=(arg if s.hc else arg//512, bytearray()); o+=[0]
            elif c==17:
                lba = arg if s.hc else arg//512; s.reads+=1
                o+=[0,0xFF,0xFF,0xFE]+list(s.disk.get(lba, block(lba)))+[0x12,0x34]
            s.out=o; return 0xFF
        return s.out.pop(0) if s.out else 0xFF
    def run(s, pc, stop, x=0, n=40_000_000):
        cpu = MPU(memory=s.mem, pc=pc); cpu.sp=0xFD
        for i in range(n):
            if cpu.pc in stop: return cpu
            if cpu.pc==0xFDED: s.txt+=chr(cpu.a&0x7F)
            cpu.step()
        raise SystemExit('estourou em %04X %s' % (cpu.pc, s.txt))
    def call(s, cmd, unit, block=0, buf=0x2000):
        for a,v in zip(range(0x42,0x48),(cmd,unit,buf&255,buf>>8,block&255,block>>8)): s.mem[a]=v
        s.mem[0x1FE],s.mem[0x1FF]=0xFF,0x02
        c = s.run(0xC720,{0x300})
        assert c.sp==0xFF and (cmd!=1 or (s.mem[0x44]|s.mem[0x45]<<8)==buf), 'pilha/ponteiro'
        return (c.p&1, c.a, c.x|c.y<<8)

def block(l):                      # conteudo de um setor de dados qualquer
    r = random.Random(l); b = bytearray(r.randrange(256) for _ in range(512)); b[1]=1; return bytes(b)

def check(t, cond):
    print(('ok  ' if cond else 'FALHOU ')+t)
    if not cond: sys.exit(1)

# sw = registro $C0F3: imagem do drive 1 (bits 0..2) e do drive 2 (bits 4..6)
for hc,mbr,spc in ((True,True,64),(False,True,8),(True,False,1)):
    disk,start = mkfs(hc,mbr,spc)
    m = M(disk,hc,0x10); c = m.run(0xC700,{0x801,0xE000})
    check('boot hc=%d mbr=%d spc=%d n=%d setores=%d'%(hc,mbr,spc,m.n,m.reads), c.pc==0x801 and c.x==0x70 and m.n==4 and m.hcr==int(hc) and m.ej==1 and m.ini==0 and bytes(m.mem[0x800+i] for i in range(512))==block(start[0]))
    ent = lambda m,i: (bytes(m.tab[16*i:16*i+11]), m.tab[16*i+11], struct.unpack_from('<I',m.tab,16*i+12)[0])
    check('tabela', ent(m,0)==(b'DISCO1  HDV',0,start[0]) and ent(m,1)==(b'DISCO2  IMG',1,start[1]) and ent(m,2)==(b'STARCPM1PO ',0xF0,1) and ent(m,3)==(b'MOCKING1DSK',0xD0,5))
    for unit,st,n in ((0x70,start[0],65535),(0xF0,start[1],16384)):
        check('status', m.call(0,unit)==(0,0,n))
        for b in (0,2,1000,n-1):
            r = m.call(1,unit,b,0x2000)
            check('le bloco %d'%b, r[:2]==(0,0) and bytes(m.mem[0x2000+i] for i in range(512))==block(st+b))
        if n<65535: check('fora do disco', m.call(1,unit,n)[:2]==(1,0x27))
        check('formatar recusado', m.call(3,unit,5)[:2]==(1,0x2B))
        dado = bytes((i*7+unit+i//256)&255 for i in range(512))
        for i,v in enumerate(dado): m.mem[0x2000+i]=v
        for b in (5,n-1):
            antes = dict(m.disk); r = m.call(2,unit,b,0x2000)
            mud = {k for k in set(m.disk)|set(antes) if m.disk.get(k)!=antes.get(k)}
            check('gravar bloco %d'%b, r[:2]==(0,0) and mud=={st+b} and m.disk[st+b]==dado)
            r = m.call(1,unit,b,0x3000)
            check('reler gravado', r[:2]==(0,0) and bytes(m.mem[0x3000+i] for i in range(512))==dado)
        if n<65535:
            antes = dict(m.disk); check('gravar fora do disco', m.call(2,unit,n)[:2]==(1,0x27) and m.disk==antes)
        m.wbad=True; antes=dict(m.disk); check('cartao recusa a gravacao', m.call(2,unit,9)[:2]==(1,0x27) and m.disk==antes); m.wbad=False
    check('leds', set(m.leds)=={1,2,4,8})
    m.sw=0x01
    for unit,st,led in ((0x70,start[1],1),(0xF0,start[0],4)):
        m.leds.clear(); r=m.call(1,unit,7)
        check('troca na hora', r[:2]==(0,0) and bytes(m.mem[0x2000+i] for i in range(512))==block(st+7) and m.leds==[led])

disk,start = mkfs(frag=True); m=M(disk,True,0x10); c=m.run(0xC700,{0x801,0xE000}); check('fragmentados: '+m.txt.strip(), c.pc==0xE000 and 'ERRO 6' in m.txt)
N=(b'PRODOS  PO ',b'DISCO1  HDV',b'JOGO    DSK',b'DISCO2  IMG',b'RODISCO DO ',b'GRANDE  PO ',b'RUIM    DSK',b'I140    IMG',b'NOTA    TXT')
S=(143360,33553920,143360,8*1024*1024,143360,819200,143361,143360,500)
disk,start = mkfs(sizes=S, names=N)
m=M(disk,True,0x10); c=m.run(0xC700,{0x801,0xE000})
e=[ent(m,i) for i in range(m.n)]
for x in e: print('   ',x)
check('lista misturada', c.pc==0x801 and e[:7]==[(N[1],0,start[1]),(N[3],1,start[3]),(N[5],2,start[5]),(N[0],0xA0,start[0]),(N[2],0x80,start[2]),(N[4],0x90,start[4]),(N[7],0x80,start[7])] and m.n==9)
m.sw=0x12; check('imagem 3 no drive 1', m.call(0,0x70)==(0,0,1600) and m.call(1,0x70,279)[:2]==(0,0) and bytes(m.mem[0x2000+i] for i in range(512))==block(start[5]+279))
m.sw=0x13; check('imagem inexistente', m.call(0,0x70)[:2]==(1,0x28))
m.ej=0; m.sw=0x10; c=m.run(0xC700,{0x801,0xE000}); check('de novo, sem ejetar', c.pc==0x801 and m.ej==0 and m.n==9)
m.s6=0x80; c=m.run(0xC700,{0xC600}); check('parte pelo disquete', m.s6==0)
N=tuple(b'D%02d     DSK'%i for i in range(40)); disk,start=mkfs(sizes=(143360,)*40,names=N,spc=8)
m=M(disk,True,0x10); c=m.run(0xC700,{0x801,0xE000}); check('40 disquetes, sem HD: '+m.txt.strip().replace(chr(13),' | '), c.pc==0xE000 and m.n==26 and ent(m,23)==(N[23],0x80,start[23]) and ent(m,24)[1]==0xF0)
m=M({},True,0x10); m.byte=lambda b:0xFF; c=m.run(0xC700,{0x801,0xE000}); check('sem cartao: '+m.txt.strip().replace(chr(13),' | '), c.pc==0xE000 and m.n==2)
print('TUDO OK, leituras')

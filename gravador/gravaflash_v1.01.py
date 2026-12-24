#!/usr/bin/env python3
# manda dados para a flash da DE1 pela ponte serial (com a FPGA carregada com o gravador)
# uso: gravaflash.py id | grava ENDHEX ARQUIVO [ENDHEX ARQUIVO...]
import sys,time,re,os
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); LOG=R+'/serial.log'; n=[int(time.time())%100000*10]
def manda(txt,espera_fim=True):
    n[0]+=1; nome='f%d.txt'%n[0]; ini=os.path.getsize(LOG)
    with open(R+'/envio/tmp_'+nome+'.part','w',newline='') as f: f.write(txt)
    os.rename(R+'/envio/tmp_'+nome+'.part',R+'/envio/'+nome)
    t=time.time()
    while time.time()-t<90:
        time.sleep(.15)
        with open(LOG,errors='replace') as f: f.seek(ini); s=f.read()
        if 'fim de '+nome in s: time.sleep(.25); f=open(LOG,errors='replace'); f.seek(ini); return f.read()
    raise SystemExit('ponte nao respondeu')
def le(a):
    for _ in range(5):
        m=re.findall(r'%05X: ((?:[0-9A-F]{2} ){15}[0-9A-F]{2})'%a, manda('M%05X\r\n'%a))
        if m: return bytes.fromhex(m[-1])
    raise SystemExit('sem leitura')
def cmd(c,ad=0,pag=0,lim=60):
    manda('W00F01:%02X %02X %02X %02X\r\nW00F00:%02X\r\n'%(ad&255,ad>>8&255,ad>>16,pag&255,c)); t=time.time()
    while time.time()-t<lim:
        r=le(0xF00)
        if r[0]==0: return r[5:]
    raise SystemExit('comando %d em %06X nao terminou'%(c,ad))
def env(b,a=0x2000):
    b=bytes(b); manda('B6\r\nV\r\n'+''.join('W%05X:%s\r\n'%(a+i,b[i:i+512].hex().upper()) for i in range(0,len(b),512)))
apag=set()
def grava(ad,b):
    b=b+b'\xff'*(-len(b)%256); B=0x8000
    for i in range(0,len(b),B):
        p=b[i:i+B]; 
        for s in ({x for x in range((ad+i)&~0x1FFF,ad+i+len(p),0x2000)} if ad+i<0x10000 else {(ad+i)&~0xFFFF}):
            if s not in apag: cmd(2,s); apag.add(s)
        for k in range(3):
            env(p); cmd(3,ad+i,len(p)>>8); r=cmd(4,ad+i,len(p)>>8); e=r[0]+256*r[1]
            print('%06X %d bytes, diferencas: %d'%(ad+i,len(p),e),flush=True)
            if not e: break
if __name__=='__main__':
    if sys.argv[1]=='id': print(cmd(1).hex(' '))
    else:
        for a,f in zip(sys.argv[2::2],sys.argv[3::2]): grava(int(a,16),open(f,'rb').read())

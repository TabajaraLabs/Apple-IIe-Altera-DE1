#!/usr/bin/env python3
# prova o programa do mouse com um cartao de mentira (py65)
from py65.devices.mpu6502 import MPU
c5=open('mouse5_c500.bin','rb').read(); c8=open('mouse5_c800.bin','rb').read()
class M:
    def __init__(s): s.r=bytearray(65536); s.pos=[0,0]; s.st=0; s.w=[]; s.v=[0]*4; s.key=0; s.r[0xFF58]=0x60; s.alto=0; s.dono=False
    def __len__(s): return 65536
    def __getitem__(s,a):
        if a==0xC000: return s.key
        if 0xC0D8<=a<=0xC0DF:
            k=a-0xC0D8
            if k in(0,2): p=s.pos[k//2]&65535; s.alto=p>>8; return p&255
            return s.alto if k in(1,3) else s.st if k==4 else s.st&14
        if 0xC500<=a<0xC600: s.dono=True; return c5[a&255]
        if a==0xCFFF: s.dono=False
        if 0xC800<=a<0xC900: assert s.dono; return c8[a&255]
        return s.r[a]
    def __setitem__(s,a,v):
        if a==0xCFFF: s.dono=False
        if 0xC0D8<=a<=0xC0DF:
            k=a-0xC0D8; s.w.append((k,v))
            if k<4: s.v[k]=v
        else: s.r[a]=v
m=M(); c=MPU(memory=m)
def chama(a,ac=0,x=0xC5,y=0x50,v=None):
    m.r[0x1FF]=0x02; m.r[0x1FE]=0xFF; c.sp=0xFD; c.pc=a; c.a=ac; c.x=x; c.y=y; n=0
    while c.pc!=0x300: c.step(); n+=1; assert n<20000,hex(c.pc)
    return c.p&1
E=lambda k:0xC500+c5[0x12+k]
assert (c5[5],c5[7],c5[0xB],c5[0xC],c5[0xFB])==(0x38,0x18,1,0x20,0xD6)
assert chama(E(7))==0 and m.w[-1]==(7,7)
assert chama(E(0),1)==0 and m.w[-1]==(4,1); assert chama(E(0),0x10)==1
m.pos=[0x1234,0xFFF0]; m.st=0xE0; assert chama(E(2))==0
assert (m.r[0x47D],m.r[0x57D],m.r[0x4FD],m.r[0x5FD],m.r[0x77D])==(0x34,0x12,0xF0,0xFF,0xE0)
m.r[0x478],m.r[0x578],m.r[0x4F8],m.r[0x5F8]=1,2,3,4
assert chama(E(5),1)==0 and m.v==[1,2,3,4] and m.w[-1]==(7,4); chama(E(5),0); assert m.w[-1]==(7,3)
m.st=8; assert chama(E(1))==0 and m.r[0x77D]==8; m.st=0; assert chama(E(1))==1
m.r[0x36:0x3A]=bytes([0,0xC5,0xF0,0xFD]); chama(0xC500,0x81); assert m.r[0x36]==7 and m.w[-1]==(4,1)
m.r[0x36:0x3A]=bytes([0xF0,0xFD,0,0xC5]); m.r[0x28:0x2A]=b'\x00\x04'
for p,st,k,q in (((0,1023),0,0,'+00000,+01023,+4'),((12345,-7),0xC0,0x80,'+12345,-00007,-1'),((65535-65536,32767),0x80,0,'-00001,+32767,+2'),((256,10000),0x40,0,'+00256,+10000,+3')):
    m.pos=list(p); m.st=st; m.key=k; chama(m.r[0x38]+256*m.r[0x39],0xA0,0,3); s=bytes(x&127 for x in m.r[0x200:0x200+c.x]).decode(); print(s,hex(m.r[0x38]))
    assert s==q and c.a==0x8D and c.y==3
print('mouse5: tudo certo')

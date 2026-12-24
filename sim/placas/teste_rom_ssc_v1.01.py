from py65.devices.mpu65c02 import MPU
r=open('roms/ssc_341-0065.bin','rb').read(); ap=open('roms/apple2e.bin','rb').read()
class M:
    def __init__(s): s.r=bytearray(65536); s.cmd=0; s.ctl=0; s.log=[]; s.rx=[]; s.lb=1
    def __len__(s): return 65536
    def __getitem__(s,a):
        if a==0xC091: return 0b11101100
        if a==0xC092: return 0b01010010
        if a==0xC098: 
            v=s.rx.pop(0) if s.rx else 0; s.log.append(('rd',v)); return v
        if a==0xC099: return 0x10|(8 if s.rx else 0)
        if a==0xC09A: return s.cmd
        if a==0xC09B: return s.ctl
        if 0xC100<=a<0xC200: return r[0x700+a-0xC100]
        if 0xC800<=a<0xD000: return r[a-0xC800]
        if a>=0xD000: return ap[a-0xC000]
        return s.r[a]
    def __setitem__(s,a,v):
        if 0xC090<=a<=0xC09F:
            s.log.append((hex(a),hex(v)))
            if a==0xC098 and s.lb: s.rx.append(v)
            if a==0xC09A: s.cmd=v
            if a==0xC09B: s.ctl=v
        elif a<0xC000: s.r[a]=v
import sys
m=M(); m.lb=int(sys.argv[1]); c=MPU(memory=m); m.r[0x21]=40; m.r[0x23]=24; m.r[0x36:0x3A]=bytes([0,0xC1,0x1B,0xFD]); m.r[0x32]=255
for ch in 'OLA SERIAL\r':
    m.log=[]; c.sp=0xFD; m.r[0x1FE:0x200]=b'\xff\x02'; c.pc=m.r[0x36]+256*m.r[0x37]; c.a=ord(ch)|128; n=0
    while c.pc!=0x300 and n<60000: c.step(); n+=1
    print(repr(ch),n,hex(c.pc),m.log[:12],hex(m.r[0x36]))

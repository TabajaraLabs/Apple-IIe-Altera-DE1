# converte .NIC (SDisk II, 512 bytes por setor) em .DSK (ordem DOS)
import sys; sys.path.insert(0,''+__import__('os').path.dirname(__import__('os').path.abspath(__file__))+'/../sim/floppy')
from nib import *
for f in sys.argv[1:]:
    b=open(f,'rb').read(); o=bytearray(143360)
    for t in range(35):
        n=[]
        for k in range(16): n+=list(b[t*8192+k*512:][:512])
        r=decodifica(n+n[:1024])
        assert {s for (x,s) in r if x==t}==set(range(16)),(f,t,len(r))
        for s in range(16): o[t*4096+DOS[s]*256:][:0]; a=t*4096+DOS[s]*256; o[a:a+256]=r[(t,s)]
    open(f[:-4]+'.dsk','wb').write(o); print(f,'ok')

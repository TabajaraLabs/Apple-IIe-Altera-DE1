import random,sys
random.seed(3)
img=bytearray(random.randrange(256) for _ in range(143360)); open('img.bin','wb').write(img)
sys.path.insert(0,'.'); from nib import *
# setor 4 da trilha 3: 5 sync + dados
new=bytes(random.randrange(256) for _ in range(256)); open('new.bin','wb').write(new)
w=[0xFF]*6+dados(new)+[0xFF]; open('w1.txt','w').write('\n'.join(map(str,w)))
f=[]; fmt=[bytes([s*3+1]*256) if s%2 else bytes(random.randrange(256) for _ in range(256)) for s in range(16)]
open('fmt.bin','wb').write(b''.join(fmt))
f=[0xFF]*40
for s in range(16): f+=ende(254,4,s)+[0xFF]*6+dados(fmt[s])+[0xFF]*27
open('w2.txt','w').write('\n'.join(map(str,f)))

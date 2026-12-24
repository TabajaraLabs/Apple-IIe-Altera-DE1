from nib import *
img=open('img.bin','rb').read(); new=open('new.bin','rb').read(); fmt=open('fmt.bin','rb').read(); sd=open('sd_out.bin','rb').read()
L=lambda n:[int(x) for x in open(n)]
def ok(n,t,m,b,ex={}):
    r=decodifica(L(n)); assert len(r)==16,(n,len(r))
    for s in range(16):
        q=ex.get(s) or b[t*4096+m[s]*256:][:256]; assert r[(t,s)]==q,(n,s)
    print('ok',n)
ok('l1.txt',5,DOS,img); ok('l2.txt',3,PO,img); ok('l3.txt',3,PO,img,{4:new})
ok('l4.txt',4,PO,img,{s:fmt[s*256:][:256] for s in range(16)})
e=bytearray(img); e[3*4096+PO[4]*256:][:0]
a=3*4096+PO[4]*256; e[a:a+256]=new
for s in range(16): a=4*4096+PO[s]*256; e[a:a+256]=fmt[s*256:][:256]
print('cartao', bytes(e)==sd); print('apos formatar:',[hex(x) for x in L('l5.txt')[:60]])

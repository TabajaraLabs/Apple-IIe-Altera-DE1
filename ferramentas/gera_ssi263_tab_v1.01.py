#!/usr/bin/env python3
# Gera src/ssi263_tab.vhd: ROM de fonemas e tabelas do modelo do SSI263,
# a partir de ssi263_defaults.h (projeto ssi263-speech, Tamas Geczy, MIT).
# uso: gera_ssi263_tab_v1.01.py ssi263_defaults.h src/ssi263_tab.vhd
import re,sys
from math import *
t=open(sys.argv[1]).read()
rom=[int(x) for x in re.search(r'default_rom_d\[576\] = \{(.*?)\};',t,re.S)[1].replace('\n','').split(',') if x.strip()]
K=(0.00255,0.02837,0.03795); C0=(3.38,1.75,4.07); BW=(0.0025,0.004,0.006,0.03,0.06)
GL=[0.750000,0.000632,0.002476,0.005384,0.009119,0.013378,0.017818,0.022078,0.025813,0.028721,0.030565,0.031197,0.028822,0.022059,0.011938]
o=[]; w=o.append
w("-- GERADO por gera_ssi263_tab_v1.01.py: nao editar.")
w("-- Dados do SSI263: projeto ssi263-speech, (c) 2026 Tamas Geczy, licenca MIT.")
w("library ieee;\nuse ieee.std_logic_1164.all;\nuse ieee.numeric_std.all;\n\npackage ssi263_tab is")
w("  type rom_t is array (0 to 63) of std_logic_vector(26 downto 0);  -- F1 F2 F3 NAS VA FA livre c1 c2")
w("  type t16 is array (0 to 15) of integer range -262144 to 262143;\n  type t64 is array (0 to 63) of integer range -262144 to 262143;\n  type t4 is array (0 to 3) of integer range -262144 to 262143;\n  type t8 is array (0 to 7) of integer range -262144 to 262143;")
def arr(n,ty,v): w("  constant %s : %s := (%s);"%(n,ty,', '.join(str(int(round(x))) for x in v)))
r=[]
for i in range(64):
    e=rom[i*9:i*9+9]; b=''.join(format(x,'04b') for x in e[:6])+''.join(str(x) for x in e[6:]); r.append('"%s"'%b)
w("  constant ROM : rom_t := (\n    "+',\n    '.join(', '.join(r[i:i+3]) for i in range(0,64,3))+");")
def sec(v,bw):
    r=exp(-pi*bw); a1=2*r*(1-v/2); a2=r*r; return a1,a2,(1-a1+a2)/4
def th(f,c): return min(K[f]*(C0[f]+c),4*.999**2)
f1=[sec(th(0,c),BW[0]) for c in range(16)]; f3=[sec(th(2,c),BW[2]) for c in range(16)]
f2=[sec(th(1,c),BW[1]*(1+.5*n)) for n in range(4) for c in range(16)]
Q16=65536; Q17=131072
arr('F1_A1','t16',[a*Q16 for a,_,_ in f1]); arr('F1_G','t16',[g*Q17 for _,_,g in f1])
arr('F2_A1','t64',[a*Q16 for a,_,_ in f2]); arr('F2_G','t64',[g*Q17 for _,_,g in f2])
arr('F2_A2','t4',[-exp(-2*pi*BW[1]*(1+.5*n))*Q17 for n in range(4)])
arr('F3_A1','t16',[a*Q16 for a,_,_ in f3]); arr('F3_G','t16',[g*Q17 for _,_,g in f3])
def fix(n,ratio,bw):
    r=exp(-pi*bw); a1=2*r*cos(2*pi*ratio); a2=r*r; return a1,a2,(1-a1+a2)/4
def c1(n,v): w("  constant %s : integer := %d;"%(n,round(v)))
c1('F1_A2',-f1[0][1]*Q17); c1('F3_A2',-f3[0][1]*Q17)
for n,ra,bw in(('F4',.163,.03),('F5',.24,.06)):
    a1,a2,g=fix(n,ra,bw); c1(n+'_A1',a1*Q16); c1(n+'_A2',-a2*Q17); c1(n+'_G',g*Q17)
rr=exp(-pi*.15); a1=2*rr*cos(2*pi*.28); a2=rr*rr
z=complex(cos(2*pi*.28),sin(2*pi*.28)); h=(1-z**-2)/(1-a1*z**-1+a2*z**-2)
c1('SH_A1',a1*Q16); c1('SH_A2',-a2*Q17); c1('SH_G',Q17/abs(h)); c1('HP_R',(1-2*pi*.004)*Q17)
arr('RECIP','t16',[65536/(16-i) for i in range(16)])
arr('ART','t8',[x*64 for x in(1.4,1.8,2.3,2.9,3.4,4.0,4.6,5.1)])
arr('GLIDE','t8',[x*64 for x in(1.0,.962,1.226,2.462,2.092,2.462,2.462,2.462)])
arr('AMPS','t4',[960,480,320,240])        # duracao de 1 a 4 quadros
s=sum(GL); arr('GLOTE','t16',[g/s*Q16 for g in GL]+[0])
arr('RUIDO','t16',[.012/15*2**24*(1+cos(2*pi*(i+.5)/16))/sqrt(1.5) for i in range(16)]); c1('RUIDO0',.012/15*2**24)
w("end package;")
open(sys.argv[2],'w').write('\n'.join(o)+'\n')

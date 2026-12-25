#!/usr/bin/env python3
# gera o esquema KiCad da placa de expansao da DE1 (GPIO_0) - v1.02 (ESP-01)
import re,uuid,json,sys
OUT='AP2E_GPIO/AP2E_GPIO'; LIBS='/usr/share/kicad/symbols/'
NS=uuid.UUID('6f0e1c52-5a7b-4c1b-9d55-0a2e00000117'); cnt=[0]
def U(): cnt[0]+=1; return str(uuid.uuid5(NS,str(cnt[0])))
root=U()
def tira(lib,nome):
    t=open(LIBS+lib+'.kicad_sym').read(); i=t.index('(symbol "%s"'%nome); d=0; j=i; s=False
    while True:
        c=t[j]
        if c=='"' and t[j-1]!='\\': s=not s
        if not s: d+=(c=='(')-(c==')')
        j+=1
        if d==0: break
    return t[i:j]
libs={}
for l,n in (('Device','R'),('Device','C'),('Device','C_Polarized'),('Device','D_Schottky'),('power','+5V'),('power','+3V3'),('power','GND'),('power','PWR_FLAG')):
    libs[l+':'+n]=tira(l,n).replace('(symbol "%s"'%n,'(symbol "%s:%s"'%(l,n),1)
corpo=[]; meus={}; tabela={}      # tabela: ref -> {pino: rede}
f=lambda v:('%.2f'%v).rstrip('0').rstrip('.')
def fio(a,b): corpo.append('(wire (pts (xy %s %s) (xy %s %s)) (stroke (width 0) (type default)) (uuid %s))'%(f(a[0]),f(a[1]),f(b[0]),f(b[1]),U()))
def rot(n,x,y,r):
    j={0:'left',180:'right',90:'left',270:'right'}[r]
    corpo.append('(label "%s" (at %s %s %d) (effects (font (size 1.27 1.27)) (justify %s bottom)) (uuid %s))'%(n,f(x),f(y),r,j,U()))
def nc(x,y): corpo.append('(no_connect (at %s %s) (uuid %s))'%(f(x),f(y),U()))
def texto(s,x,y,t=1.5,b=False): corpo.append('(text "%s" (at %s %s 0) (effects (font (size %s %s)%s) (justify left bottom)) (uuid %s))'%(s.replace('\n','\\n'),f(x),f(y),t,t,' bold' if b else '',U()))
def moldura(x,y,x2,y2,tit):
    x+=2; x2-=2; y+=2 if y==12 else 0
    corpo.append('(rectangle (start %s %s) (end %s %s) (stroke (width 0.2) (type dash)) (fill (type none)) (uuid %s))'%(f(x),f(y),f(x2),f(y2),U())); texto(tit,x+2,y+4.2,2,True)
def inst(lib,ref,val,x,y,r,pinos,fp='',rp=None,vp=None,just='left',oculto=False):
    rp=rp or (x+2.54,y-1.27); vp=vp or (x+2.54,y+1.27); u=U()
    if r==90: just={'left':'right','right':'left'}[just]   # o KiCad espelha o texto a 90 graus
    p='(symbol (lib_id "%s") (at %s %s %d) (unit 1) (in_bom %s) (on_board yes) (dnp no) (uuid %s)'%(lib,f(x),f(y),r,'no' if ref[0]=='#' else 'yes',u)
    ra=(360-r)%180
    def prop(n,v,px,py,h=False): return ' (property "%s" "%s" (at %s %s %d) (effects (font (size 1.27 1.27)) (justify %s)%s))'%(n,v,f(px),f(py),ra,just,' hide' if h else '')
    p+=prop('Reference',ref,*rp,ref[0]=='#')+prop('Value',val,*vp,oculto)+prop('Footprint',fp,x,y,True)+prop('Datasheet','~',x,y,True)
    p+=''.join(' (pin "%s" (uuid %s))'%(q,U()) for q in pinos)
    p+=' (instances (project "AP2E_GPIO" (path "/%s" (reference "%s") (unit 1)))))'%(root,ref); corpo.append(p)
npw=[0]
PWR=('+5V','+3V3','GND')
def forca(n,x,y,lado):   # lado: 'c' cima, 'b' baixo, 'e' esquerda, 'd' direita
    npw[0]+=1; r={'GND':{'b':0,'d':90,'c':180,'e':270}}.get(n,{'c':0,'e':90,'b':180,'d':270})[lado]
    d={'e':(-3.2,-.75),'d':(3.2,-.75),'c':(0,-3.6),'b':(0,4)}[lado]
    inst('power:'+n,'#PWR%03d'%npw[0],n,x,y,r,['1'],vp=(x+d[0],y+d[1]),just={'e':'right','d':'left','c':'left','b':'left'}[lado])
def liga(n,x,y,lado):
    d={'e':(-1,0),'d':(1,0),'c':(0,-1),'b':(0,1)}[lado]
    if n is None: nc(x,y); return
    if n in PWR:
        x2,y2=x+2.54*d[0],y+2.54*d[1]; fio((x,y),(x2,y2)); forca(n,x2,y2,lado)
    else:
        k=5.08 if lado in 'ed' else 2.54
        fio((x,y),(x+k*d[0],y+k*d[1])); rot(n,x+k*d[0],y+k*d[1],{'e':180,'d':0,'c':90,'b':270}[lado])
def caixa(ref,val,fp,x,y,L,esq,dir_):
    """esq/dir_: (numero, nome, rede) de cima para baixo; rede '-' = sem ligacao; None = espaco"""
    n=max(len(esq),len(dir_)); nome=re.sub(r'[^A-Za-z0-9_]','_',ref+'_'+val.split(' ')[0]); H=2.54*(n+1); w=L/2; tabela[ref]={}
    s='(symbol "AP2E:%s" (pin_names (offset 0.5)) (in_bom yes) (on_board yes)'%nome
    for k,v,yy,h in (('Reference',re.match('[A-Z]+',ref)[0],0,''),('Value',nome,-2.54,''),('Footprint',fp,0,' hide'),('Datasheet','~',0,' hide')):
        s+=' (property "%s" "%s" (at 0 %s 0) (effects (font (size 1.27 1.27))%s))'%(k,v,f(yy),h)
    s+=' (symbol "%s_0_1" (rectangle (start %s 0) (end %s %s) (stroke (width 0.254) (type default)) (fill (type background))))'%(nome,f(-w),f(w),f(-H))
    s+=' (symbol "%s_1_1"'%nome; ps=[]
    for lado,col in (('e',esq),('d',dir_)):
        for i,p in enumerate(col):
            if p is None: continue
            num,nm,rede=p; yy=2.54*(i+1); px=(-w-2.54) if lado=='e' else (w+2.54)
            s+=' (pin passive line (at %s %s %d) (length 2.54) (name "%s" (effects (font (size 1.27 1.27)))) (number "%s" (effects (font (size 1.27 1.27)))))'%(f(px),f(-yy),0 if lado=='e' else 180,nm,num)
            ps.append(str(num)); liga(None if rede=='-' else rede,x+px,y+yy,lado); tabela[ref][str(num)]=rede
    libs['AP2E:'+nome]=s+'))'; inst('AP2E:'+nome,ref,val,x,y,0,ps,fp,(x-w,y-3.4),(x-w,y-1.2))
def dois(lib,ref,val,fp,x,y,a,b):  # vertical: pino 1 em cima
    tabela[ref]={'1':a,'2':b}; inst(lib,ref,val,x,y,0,['1','2'],fp,(x+2,y-1),(x+2,y+1.4)); liga(a,x,y-3.81,'c'); liga(b,x,y+3.81,'b')
FR='Resistor_THT:R_Axial_DIN0207_L6.3mm_D2.5mm_P10.16mm_Horizontal'; FC='Capacitor_THT:C_Disc_D5.0mm_W2.5mm_P5.00mm'
R=lambda ref,v,x,y,a,b: dois('Device:R',ref,v,FR,x,y,a,b)
C=lambda ref,v,x,y,a,b: dois('Device:C',ref,v,FC,x,y,a,b)
# ---------- conector da DE1
g={0:'ESP_RXD',1:'ESP_TXD',2:'ESP_IO0',3:'RES_4',4:'RES_5',5:'ESP_RST_N',6:'MOUSE_CLK',7:'MOUSE_DAT',8:'RES_9',9:'RES_10',18:'PRN_STB_N',19:'PRN_ACK_N',20:'PRN_BUSY',21:'PRN_PE',22:'PRN_SEL',23:'PDL_TRIG_N',24:'PDL0',25:'PDL1',26:'PDL2',27:'PDL3',28:'PB0',29:'PB1',30:'PB2',31:'AN0',32:'AN1',33:'AN2',34:'AN3',35:'C040_N'}
for i in range(8): g[10+i]='PRN_D%d'%i
pino={11:('5V','+5V'),12:('GND','GND'),29:('3V3','+3V3'),30:('GND','GND')}; k=0
for p in range(1,41):
    if p not in pino: pino[p]=('IO%d'%k,g[k]); k+=1
moldura(10,12,92,122,'DE1: conector GPIO_0 (JP1)')
caixa('J1','DE1_GPIO_0','Connector_PinSocket_2.54mm:PinSocket_2x20_P2.54mm_Vertical',50.8,27.94,20.32,[(p,)+pino[p] for p in range(1,41,2)],[(p,)+pino[p] for p in range(2,41,2)])
texto('Cabo chato de 40 vias, pino 1 com pino 1.\nSinais da FPGA: 3,3 V. Nunca aplicar 5 V.',14,94,1.6)
texto('Pinos 4, 5, 9 e 10: reserva.',14,102,1.6)
# ---------- ESP-01
moldura(10,126,92,176,'ESP-01 (Uthernet II, slot 3)')
caixa('J2','ESP-01 (soquete 2x4)','Connector_PinSocket_2.54mm:PinSocket_2x04_P2.54mm_Vertical',38.1,139.7,15.24,[(8,'VCC','+3V3_E'),(6,'CH_PD','E_EN'),(7,'RST','ESP_RST_N'),(1,'GND','GND')],[(4,'RXD','E_RXD'),(5,'TXD','E_TXD'),(3,'GPIO0','ESP_IO0'),(2,'GPIO2','E_IO2')])
caixa('U5','LD1117V33','Package_TO_SOT_THT:TO-220-3_Vertical',73.66,152.4,10.16,[(3,'IN','+5V'),(1,'GND','GND')],[(2,'OUT','+3V3_E')])
texto('RXD e TXD a 2,857 Mbps: fios curtos.\nSW8 da DE1 grava o ESP pela RS-232.',14,172,1.4)
# ---------- mouse
moldura(10,180,92,254,'Mouse PS/2 (slot 5)')
caixa('Q1','BSS138','Package_TO_SOT_SMD:SOT-23',35.56,195.58,10.16,[(1,'G','+3V3'),(2,'S','MOUSE_CLK')],[None,(3,'D','MS_CLK')])
caixa('Q2','BSS138','Package_TO_SOT_SMD:SOT-23',35.56,213.36,10.16,[(1,'G','+3V3'),(2,'S','MOUSE_DAT')],[None,(3,'D','MS_DAT')])
R('R15','10k',17.78,236.22,'+3V3','MOUSE_CLK'); R('R16','10k',30.48,236.22,'+3V3','MOUSE_DAT'); R('R17','4k7',43.18,236.22,'+5V','MS_CLK'); R('R18','4k7',55.88,236.22,'+5V','MS_DAT')
caixa('J3','MiniDIN6_PS2','',74.93,205.74,12.7,[(1,'DAT','MS_DAT'),(5,'CLK','MS_CLK'),(4,'5V','+5V'),(3,'GND','GND'),(2,'NC','-'),(6,'NC','-')],[])
# ---------- impressora
moldura(98,12,262,122,'Impressora paralela (Pro Grappler, slot 2)')
caixa('U1','74HCT245','Package_DIP:DIP-20_W7.62mm',129.54,27.94,15.24,[(1,'DIR','+5V'),(19,'/OE','GND')]+[(2+i,'A%d'%i,'PRN_D%d'%i) for i in range(8)],[(20,'VCC','+5V'),(10,'GND','GND')]+[(18-i,'B%d'%i,'LP_D%d'%i) for i in range(8)])
caixa('U3','74HC4050','Package_DIP:DIP-16_W7.62mm',129.54,68.58,15.24,[(1,'VCC','+3V3'),(3,'A1','LP_ACK'),(5,'A2','LP_BUSY'),(7,'A3','LP_PE'),(9,'A4','LP_SEL'),(11,'A5','GND'),(14,'A6','GND'),(8,'GND','GND')],[(13,'NC','-'),(2,'Y1','PRN_ACK_N'),(4,'Y2','PRN_BUSY'),(6,'Y3','PRN_PE'),(10,'Y4','PRN_SEL'),(12,'Y5','-'),(15,'Y6','-'),(16,'NC','-')])
db=[(1,'STB','LP_STB_N')]+[(2+i,'D%d'%i,'LP_D%d'%i) for i in range(8)]+[(10,'ACK','LP_ACK'),(11,'BUSY','LP_BUSY'),(12,'PE','LP_PE'),(13,'SEL','LP_SEL')]
dd=[(14,'AUTOFD','LP_AFD'),(15,'ERROR','-'),(16,'INIT','LP_INIT'),(17,'SELIN','GND')]+[(p,'GND','GND') for p in range(18,26)]
caixa('J4','DB25_femea','Connector_Dsub:DSUB-25_Socket_Horizontal_P2.77x2.84mm_EdgePinOffset7.70mm_Housed_MountingHolesOffset9.12mm',213.36,27.94,20.32,db,dd)
for i,(r,n) in enumerate((('R19','LP_ACK'),('R20','LP_BUSY'),('R21','LP_PE'),('R22','LP_SEL'),('R23','LP_AFD'),('R24','LP_INIT'))): R(r,'4k7',177.8+12.7*i,83.82,'+5V',n)
texto('U3 alimentado em 3,3 V: as entradas do 74HC4050 aceitam 5 V.\nPinagem do DB25 igual a do PC (cabo comum para Centronics).',165,112,1.6)
# ---------- joystick
moldura(98,126,410,254,'Joystick (Apple IIe) com 558')
caixa('U2','74HCT244','Package_DIP:DIP-20_W7.62mm',129.54,142.24,15.24,[(1,'/1OE','GND'),(19,'/2OE','GND'),(2,'1A0','PRN_STB_N'),(4,'1A1','PDL_TRIG_N'),(6,'1A2','C040_N'),(8,'1A3','AN0'),(11,'2A0','AN1'),(13,'2A1','AN2'),(15,'2A2','AN3'),(17,'2A3','GND')],[(20,'VCC','+5V'),(10,'GND','GND'),(18,'1Y0','LP_STB_N'),(16,'1Y1','TRIG5_N'),(14,'1Y2','JOY_C040_N'),(12,'1Y3','JOY_AN0'),(9,'2Y0','JOY_AN1'),(7,'2Y1','JOY_AN2'),(5,'2Y2','JOY_AN3'),(3,'2Y3','-')])
caixa('U4','NE558','Package_DIP:DIP-16_W7.62mm',129.54,185.42,17.78,[(5,'VCC','+5V'),(13,'RESET','+5V'),(4,'CTRL','CTRL_558'),(2,'TIM_A','TIM0'),(7,'TIM_B','TIM1'),(10,'TIM_C','TIM2'),(15,'TIM_D','TIM3'),(12,'GND','GND')],[(1,'OUT_A','PDL0'),(8,'OUT_B','PDL1'),(9,'OUT_C','PDL2'),(16,'OUT_D','PDL3'),(3,'TRG_A','TRIG5_N'),(6,'TRG_B','TRIG5_N'),(11,'TRG_C','TRIG5_N'),(14,'TRG_D','TRIG5_N')])
for i in range(4):
    x=187.96+15.24*i
    R('R%d'%(1+i),'100',x,144.78,'JOY_PDL%d'%i,'TIM%d'%i); C('C%d'%(1+i),'22n',x,170.18,'TIM%d'%i,'GND'); R('R%d'%(5+i),'4k7',x,195.58,'+3V3','PDL%d'%i)
C('C5','100n',114.3,226.06,'CTRL_558','GND')
for i in range(3):
    x=254+15.24*i
    R('R%d'%(9+i),'1k2',x,144.78,'JOY_PB%d'%i,'PB%d'%i); R('R%d'%(12+i),'2k2',x,170.18,'PB%d'%i,'GND')
caixa('J5','DB9_femea_joystick','Connector_Dsub:DSUB-9_Socket_Horizontal_P2.77x2.84mm_EdgePinOffset7.70mm_Housed_MountingHolesOffset9.12mm',332.74,142.24,17.78,[(7,'PB0','JOY_PB0'),(1,'PB1','JOY_PB1'),(6,'PB2','JOY_PB2'),(2,'5V','+5V'),(3,'GND','GND')],[(5,'PDL0','JOY_PDL0'),(8,'PDL1','JOY_PDL1'),(4,'PDL2','JOY_PDL2'),(9,'PDL3','JOY_PDL3')])
caixa('J6','GAME_IO_DIP16','Package_DIP:DIP-16_W7.62mm_Socket',332.74,180.34,20.32,[(1,'5V','+5V'),(2,'PB0','JOY_PB0'),(3,'PB1','JOY_PB1'),(4,'PB2','JOY_PB2'),(5,'C040','JOY_C040_N'),(6,'PDL0','JOY_PDL0'),(7,'PDL2','JOY_PDL2'),(8,'GND','GND')],[(16,'NC','-'),(15,'AN0','JOY_AN0'),(14,'AN1','JOY_AN1'),(13,'AN2','JOY_AN2'),(12,'AN3','JOY_AN3'),(11,'PDL3','JOY_PDL3'),(10,'PDL1','JOY_PDL1'),(9,'NC','-')])
texto('J5: conector traseiro do IIe.  J6: soquete interno de 16 pinos (com os annunciators).\nTempo do 558 = 150k x 22n = 3,3 ms no maximo.  Saidas em coletor aberto, puxadas a 3,3 V.\nBotoes ligam a +5 V; o divisor 1k2/2k2 entrega 3,2 V a FPGA.',190,226,1.6)
# ---------- alimentacao
moldura(268,12,410,122,'Alimentacao e reserva')
dois('Device:C_Polarized','C10','470u','Capacitor_THT:CP_Radial_D10.0mm_P5.00mm',281.94,38.1,'+5V','GND'); dois('Device:C_Polarized','C11','10u','Capacitor_THT:CP_Radial_D5.0mm_P2.50mm',299.72,38.1,'+3V3','GND')
for i,(r,n,t) in enumerate((('C6','+5V','U1'),('C7','+5V','U2'),('C8','+3V3','U3'),('C9','+5V','U4'))): C(r,'100n',317.5+15.24*i,38.1,n,'GND'); texto('junto ao '+t,313+15.24*i,52,1.2)
caixa('J7','RESERVA','Connector_PinHeader_2.54mm:PinHeader_1x06_P2.54mm_Vertical',284.48,63.5,12.7,[],[(1,'3V3','+3V3'),(2,'P4','RES_4'),(3,'P5','RES_5'),(4,'P9','RES_9'),(5,'P10','RES_10'),(6,'GND','GND')])
for i,(r,v,a,b) in enumerate((('R25','10k','+3V3_E','E_EN'),('R26','10k','+3V3_E','ESP_RST_N'),('R27','10k','+3V3_E','ESP_IO0'),('R28','10k','+3V3_E','E_IO2'),('R29','220','ESP_RXD','E_RXD'),('R30','220','E_TXD','ESP_TXD'))): R(r,v,317.5+12.7*i,71.12,a,b)
C('C12','100n',317.5,104.14,'+5V','GND'); dois('Device:C_Polarized','C13','220u','Capacitor_THT:CP_Radial_D8.0mm_P3.50mm',330.2,104.14,'+3V3_E','GND'); C('C14','100n',345.44,104.14,'+3V3_E','GND')
texto('C12 a C14 e R25 a R30: junto ao U5 e ao ESP-01',313,118.5,1.4)
for i,n in enumerate(PWR):
    x=360.68+12.7*i; npw[0]+=1; inst('power:PWR_FLAG','#FLG%02d'%i,'PWR_FLAG',x,96.52,0,['1'],oculto=True); fio((x,96.52),(x,99.06)); forca(n,x,99.06,'b')
texto('Os 5 V vem da fonte da\nDE1 pelo pino 11 e\nalimentam tudo.',274,96,1.6)
s='(kicad_sch (version 20230121) (generator eeschema) (uuid %s) (paper "A3")\n(title_block (title "Apple IIe na DE1 - placa de expansao do GPIO_0") (date "2026-12-25") (rev "1.02") (company "Tabajara Labs"))\n(lib_symbols\n%s\n)\n%s\n(sheet_instances (path "/" (page "1"))))\n'%(root,'\n'.join(libs.values()),'\n'.join(corpo))
open(OUT+'.kicad_sch','w').write(s)
open('AP2E_GPIO/AP2E.kicad_sym','w').write('(kicad_symbol_lib (version 20220914) (generator kicad_symbol_editor)\n'+'\n'.join(v.replace('(symbol "AP2E:','(symbol "',1) for k,v in libs.items() if k.startswith('AP2E:'))+'\n)\n')
open('AP2E_GPIO/sym-lib-table','w').write('(sym_lib_table\n  (version 7)\n  (lib (name "AP2E")(type "KiCad")(uri "${KIPRJMOD}/AP2E.kicad_sym")(options "")(descr ""))\n)\n')
open(OUT+'.kicad_pro','w').write(json.dumps({"meta":{"filename":"AP2E_GPIO.kicad_pro","version":1},"schematic":{},"sheets":[[root,""]]},indent=1))
json.dump(tabela,open('/tmp/tab.json','w'))

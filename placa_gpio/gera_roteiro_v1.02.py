#!/usr/bin/env python3
# roteiro de montagem em placa furadinha, tirado da tabela de ligacoes do esquema
import json,collections
T=json.load(open('/tmp/tab.json'))
for r in ('Q1','Q2','R15','R16','R17','R18'): T.pop(r)       # trocados pelo modulo
T['M1']={'LV':'+3V3','HV':'+5V','GND':'GND','LV1':'MOUSE_CLK','HV1':'MS_CLK','LV2':'MOUSE_DAT','HV2':'MS_DAT'}
redes=collections.defaultdict(list)
for r,d in T.items():
    for p,n in d.items():
        if n!='-': redes[n].append((r,p))
E1={'1':'GND','2':'GPIO2','3':'GPIO0','4':'RXD','5':'TXD','6':'CH_PD','7':'RST','8':'VCC'}
def no(r,p): return r if r[0]=='R' or (r[0]=='C' and r not in('C10','C11','C13')) else (r+(' (+)' if p=='1' else ' (-)')) if r in('C10','C11','C13') else 'J2-'+E1[p] if r=='J2' else r+'-'+p
usadas=set()
def tab(ns):
    o='| Feito | Sinal | Ligar entre si |\n|:-:|---|---|\n'
    for n in ns:
        assert len(redes[n])>1,n; usadas.add(n); o+='| ☐ | %s | %s |\n'%(n,', '.join(no(*x) for x in redes[n]))
    return o+'\n'
def alim(refs):
    o='| Feito | Alimentação | Pinos |\n|:-:|---|---|\n'
    for n in ('+5V','+3V3','GND'):
        l=[no(r,p) for r,p in redes[n] if r in refs]
        for r,p in redes[n]:
            if r in refs: feitos.add((r,p))
        if l: o+='| ☐ | %s | %s |\n'%(n,', '.join(l))
    return o+'\n'
feitos=set()
s='''---
title: "Placa de expansão da DE1 — montagem em placa furadinha v1.02"
date: "25/12/2026"
---

Tirado do esquema `AP2E_GPIO_esquema_v1.02.pdf`. Cada linha das tabelas é um sinal: **todos os pinos da linha se ligam entre si**. "U4-1" é o pino 1 do U4; resistores e capacitores comuns não têm lado.

Cada etapa funciona sozinha e a FPGA já aceita a falta das outras. Monte, teste e só depois passe à seguinte.

# Material

| Peça | Ref. | Quantidade |
|---|---|---|
| 74HCT245, DIP 20 | U1 | 1 |
| 74HCT244, DIP 20 | U2 | 1 |
| 74HC4050, DIP 16 | U3 | 1 |
| NE558, DIP 16 | U4 | 1 |
| Módulo conversor de nível bidirecional 3,3 V / 5 V, 4 canais (com BSS138) | M1 | 1 |
| LD1117V33 (regulador de 3,3 V, TO-220) | U5 | 1 |
| ESP-01 | J2 | 1 |
| Resistor 100 ohms | R1 a R4 | 4 |
| Resistor 4k7 | R5 a R8, R19 a R24 | 10 |
| Resistor 1k2 | R9 a R11 | 3 |
| Resistor 2k2 | R12 a R14 | 3 |
| Resistor 10k | R25 a R28 | 4 |
| Resistor 220 ohms | R29, R30 | 2 |
| Capacitor 22 nF, de preferência poliéster | C1 a C4 | 4 |
| Capacitor 100 nF | C5 a C9, C12, C14 | 7 |
| Eletrolítico 470 µF / 10 V ou mais | C10 | 1 |
| Eletrolítico 10 µF | C11 | 1 |
| Eletrolítico 220 µF | C13 | 1 |
| Soquetes DIP 20 e DIP 16 | U1 a U4, J6 | 2 e 3 |
| Barra de pinos 2x20 e cabo chato de 40 vias | J1 | 1 |
| Soquete de 2x4 pinos | J2 | 1 |
| Mini-DIN 6 fêmea, DB9 fêmea, DB25 fêmea | J3, J5, J4 | 1 de cada |

- **Use HCT no U1 e no U2.** O 74HC comum em 5 V não garante a leitura dos 3,3 V da FPGA.
- **O U3 é HC, não HCT**, e trabalha em 3,3 V. É o único dos quatro que não vai nos 5 V.
- Os resistores R15 a R18 do esquema não entram: o módulo M1 já tem os dele.
- DB25, DB9 e mini-DIN não encaixam nos furos de 2,54 mm. Ligue-os por fios ou cabo chato.

# Cuidados

- O pino 1 do cabo na placa vai no pino 1 do GPIO_0 da DE1. O cabo invertido põe tensão nos lugares errados.
- **Se usar barra de pinos com cabo, confira cada contato com o multímetro antes de ligar**: pino 11 da DE1 tem de chegar no +5 V e o 12 no terra.
- Ligue e desligue a placa sempre com a DE1 desligada.
- Os integrados e o módulo só entram depois da etapa 1 conferida.

# Etapa 1: alimentação

'''
s+=alim({'J1','C10','C11'})
s+='''Faça três trilhas de fio grosso: +5 V, +3,3 V e terra.

**Teste, com a DE1 desligada:** nenhuma das três pode estar em curto com outra. **Com ela ligada:** cerca de 5 V no J1-11 e 3,3 V no J1-29.

# Etapa 2: joystick

'''+alim({'U2','U4','J5','J6','C7','C9','C5','C1','C2','C3','C4','R5','R6','R7','R8','R12','R13','R14'})
s+='O C7 fica junto do U2 e o C9 junto do U4.\n\n'
s+=tab(['PDL_TRIG_N','TRIG5_N','CTRL_558']+[x%i for i in range(4) for x in ('JOY_PDL%d','TIM%d','PDL%d')]+[x%i for i in range(3) for x in ('JOY_PB%d','PB%d')])
s+='Annunciators e strobe, só para o soquete interno J6 (pode deixar para depois; nesse caso ligue ao terra as entradas U2-6, U2-8, U2-11, U2-13 e U2-15):\n\n'
s+=tab([x%i for i in range(4) for x in ('AN%d','JOY_AN%d')]+['C040_N','JOY_C040_N'])
s+='''Enquanto a etapa 4 não estiver pronta, ligue o U2-2 ao terra.

**Teste:** com o joystick ligado, no BASIC:

```
10 PRINT PDL(0),PDL(1),PEEK(49249),PEEK(49250)
20 FOR I=1 TO 200: NEXT: GOTO 10
```

Os dois primeiros números vão de 0 a 255 com o manche. Os outros dois passam de 127 com os botões apertados. Se um eixo ficar parado perto do meio, a FPGA não está vendo a saída do 558 desse eixo.

# Etapa 3: mouse

'''+alim({'M1','J3'})+tab(['MOUSE_CLK','MS_CLK','MOUSE_DAT','MS_DAT'])
s+='''No módulo, o lado **LV** é o da FPGA e o **HV** é o do mouse. Os nomes dos pinos variam um pouco (LV1/HV1, A1/B1). O módulo tem de ser do tipo com BSS138; os com TXS0108 costumam se dar mal com PS/2.

Numeração do mini-DIN conforme o esquema: 1 dado, 3 terra, 4 +5 V, 5 relógio. Confira com o multímetro usando o cabo do próprio mouse, porque a vista de frente e a de trás são espelhadas.

**Teste**, no BASIC:

```
10 PR#5: PRINT CHR$(1): PR#0: IN#5
20 INPUT "";X,Y,B: PRINT X,Y,B: GOTO 20
```

# Etapa 4: impressora

'''+alim({'U1','U3','J4','C6','C8','R19','R20','R21','R22','R23','R24'})
s+='O C6 fica junto do U1 e o C8 junto do U3. Se o U2-2 estava no terra, solte-o antes.\n\n'
s+=tab([x%i for i in range(8) for x in ('PRN_D%d','LP_D%d')]+['PRN_STB_N','LP_STB_N']+[y for x in ('ACK','BUSY','PE','SEL') for y in ('LP_'+x,'PRN_'+x+('_N' if x=='ACK' else ''))]+['LP_AFD','LP_INIT'])
s+='''**Teste:** `PR#2` e `PRINT "OLA"`. Sem impressora ligada, o `PR#2` fica esperando; o reset (KEY0) recupera.

# Etapa 5: ESP-01

O ESP-01 trabalha **só em 3,3 V** e puxa picos de mais de 300 mA quando transmite. Por isso tem um regulador próprio (U5), ligado nos 5 V, em vez de usar os 3,3 V da DE1.

'''+alim({'J2','U5','C12','C13','C14'})+tab(['+3V3_E','E_EN','ESP_RST_N','ESP_IO0','E_IO2','ESP_RXD','E_RXD','E_TXD','ESP_TXD'])
s+='''Visto de frente, com a letra virada para você, o LD1117V33 tem os pinos **1 terra, 2 saída, 3 entrada**. A aba de metal é a saída: não a encoste no terra.

## Pinos do ESP-01

São duas fileiras de 4:

| Fileira | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| A | GND | GPIO2 | GPIO0 | RXD |
| B | TXD | CH_PD | RST | VCC |

O GND fica ao lado do TXD numa ponta, e o RXD ao lado do VCC na outra. O perigo é encaixar virado, porque isso inverte a alimentação. **Para achar o GND com certeza**, use o multímetro no bipe: ele tem ligação com o pino 4 do chip de memória de 8 pinos que fica no módulo. O VCC tem ligação com o pino 8 do mesmo chip. Marque o lado certo no soquete.

**Teste, antes de encaixar o ESP-01:** ligue a DE1 e meça 3,3 V entre J2-VCC e J2-GND. J2-CH_PD, J2-GPIO2 e J2-GPIO0 também devem dar 3,3 V.

## Gravar o programa

A DE1 grava o ESP-01 pela mesma RS-232 da COM9. Não precisa de adaptador.

1. Feche a ponte serial, para soltar a COM9.
2. Baixe a SW8 e depois **suba a SW8**. A FPGA põe o ESP-01 em modo de gravação.
3. Abra `esp8266\\grava_esp01_v1.02.bat` e espere terminar.
4. **Baixe a SW8.** O ESP-01 reinicia e começa a trabalhar.

Em uns 20 segundos aparece no celular a rede **AP2E-REDE**. Entre nela e abra `http://192.168.4.1`: a página deve dizer "FPGA: respondendo". Escolha a sua rede ali mesmo.

# Reserva

'''+alim({'J7'})+tab(['RES_4','RES_5','RES_9','RES_10'])
s+='Quatro pinos livres da FPGA e as alimentações, numa barra J7 de 6 pinos. Opcional.\n'
falt=[n for n in redes if n not in usadas and n not in('+5V','+3V3','GND')]; fp=[x for n in('+5V','+3V3','GND') for x in redes[n] if x not in feitos]
print('sinais fora do roteiro',falt,'alimentacao fora',fp)
open('montagem_furadinha_v1.02.md','w').write(s)

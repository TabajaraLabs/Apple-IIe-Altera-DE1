---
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

| Feito | Alimentação | Pinos |
|:-:|---|---|
| ☐ | +5V | J1-11, C10 (+) |
| ☐ | +3V3 | J1-29, C11 (+) |
| ☐ | GND | J1-12, J1-30, C10 (-), C11 (-) |

Faça três trilhas de fio grosso: +5 V, +3,3 V e terra.

**Teste, com a DE1 desligada:** nenhuma das três pode estar em curto com outra. **Com ela ligada:** cerca de 5 V no J1-11 e 3,3 V no J1-29.

# Etapa 2: joystick

| Feito | Alimentação | Pinos |
|:-:|---|---|
| ☐ | +5V | U2-20, U4-5, U4-13, J5-2, J6-1, C7, C9 |
| ☐ | +3V3 | R5, R6, R7, R8 |
| ☐ | GND | U2-1, U2-19, U2-17, U2-10, U4-12, C1, C2, C3, C4, C5, R12, R13, R14, J5-3, J6-8, C7, C9 |

O C7 fica junto do U2 e o C9 junto do U4.

| Feito | Sinal | Ligar entre si |
|:-:|---|---|
| ☐ | PDL_TRIG_N | J1-26, U2-4 |
| ☐ | TRIG5_N | U2-16, U4-3, U4-6, U4-11, U4-14 |
| ☐ | CTRL_558 | U4-4, C5 |
| ☐ | JOY_PDL0 | R1, J5-5, J6-6 |
| ☐ | TIM0 | U4-2, R1, C1 |
| ☐ | PDL0 | J1-27, U4-1, R5 |
| ☐ | JOY_PDL1 | R2, J5-8, J6-10 |
| ☐ | TIM1 | U4-7, R2, C2 |
| ☐ | PDL1 | J1-28, U4-8, R6 |
| ☐ | JOY_PDL2 | R3, J5-4, J6-7 |
| ☐ | TIM2 | U4-10, R3, C3 |
| ☐ | PDL2 | J1-31, U4-9, R7 |
| ☐ | JOY_PDL3 | R4, J5-9, J6-11 |
| ☐ | TIM3 | U4-15, R4, C4 |
| ☐ | PDL3 | J1-32, U4-16, R8 |
| ☐ | JOY_PB0 | R9, J5-7, J6-2 |
| ☐ | PB0 | J1-33, R9, R12 |
| ☐ | JOY_PB1 | R10, J5-1, J6-3 |
| ☐ | PB1 | J1-34, R10, R13 |
| ☐ | JOY_PB2 | R11, J5-6, J6-4 |
| ☐ | PB2 | J1-35, R11, R14 |

Annunciators e strobe, só para o soquete interno J6 (pode deixar para depois; nesse caso ligue ao terra as entradas U2-6, U2-8, U2-11, U2-13 e U2-15):

| Feito | Sinal | Ligar entre si |
|:-:|---|---|
| ☐ | AN0 | J1-36, U2-8 |
| ☐ | JOY_AN0 | U2-12, J6-15 |
| ☐ | AN1 | J1-37, U2-11 |
| ☐ | JOY_AN1 | U2-9, J6-14 |
| ☐ | AN2 | J1-38, U2-13 |
| ☐ | JOY_AN2 | U2-7, J6-13 |
| ☐ | AN3 | J1-39, U2-15 |
| ☐ | JOY_AN3 | U2-5, J6-12 |
| ☐ | C040_N | J1-40, U2-6 |
| ☐ | JOY_C040_N | U2-14, J6-5 |

Enquanto a etapa 4 não estiver pronta, ligue o U2-2 ao terra.

**Teste:** com o joystick ligado, no BASIC:

```
10 PRINT PDL(0),PDL(1),PEEK(49249),PEEK(49250)
20 FOR I=1 TO 200: NEXT: GOTO 10
```

Os dois primeiros números vão de 0 a 255 com o manche. Os outros dois passam de 127 com os botões apertados. Se um eixo ficar parado perto do meio, a FPGA não está vendo a saída do 558 desse eixo.

# Etapa 3: mouse

| Feito | Alimentação | Pinos |
|:-:|---|---|
| ☐ | +5V | J3-4, M1-HV |
| ☐ | +3V3 | M1-LV |
| ☐ | GND | J3-3, M1-GND |

| Feito | Sinal | Ligar entre si |
|:-:|---|---|
| ☐ | MOUSE_CLK | J1-7, M1-LV1 |
| ☐ | MS_CLK | J3-5, M1-HV1 |
| ☐ | MOUSE_DAT | J1-8, M1-LV2 |
| ☐ | MS_DAT | J3-1, M1-HV2 |

No módulo, o lado **LV** é o da FPGA e o **HV** é o do mouse. Os nomes dos pinos variam um pouco (LV1/HV1, A1/B1). O módulo tem de ser do tipo com BSS138; os com TXS0108 costumam se dar mal com PS/2.

Numeração do mini-DIN conforme o esquema: 1 dado, 3 terra, 4 +5 V, 5 relógio. Confira com o multímetro usando o cabo do próprio mouse, porque a vista de frente e a de trás são espelhadas.

**Teste**, no BASIC:

```
10 PR#5: PRINT CHR$(1): PR#0: IN#5
20 INPUT "";X,Y,B: PRINT X,Y,B: GOTO 20
```

# Etapa 4: impressora

| Feito | Alimentação | Pinos |
|:-:|---|---|
| ☐ | +5V | U1-1, U1-20, R19, R20, R21, R22, R23, R24, C6 |
| ☐ | +3V3 | U3-1, C8 |
| ☐ | GND | U1-19, U1-10, U3-11, U3-14, U3-8, J4-17, J4-18, J4-19, J4-20, J4-21, J4-22, J4-23, J4-24, J4-25, C6, C8 |

O C6 fica junto do U1 e o C8 junto do U3. Se o U2-2 estava no terra, solte-o antes.

| Feito | Sinal | Ligar entre si |
|:-:|---|---|
| ☐ | PRN_D0 | J1-13, U1-2 |
| ☐ | LP_D0 | U1-18, J4-2 |
| ☐ | PRN_D1 | J1-14, U1-3 |
| ☐ | LP_D1 | U1-17, J4-3 |
| ☐ | PRN_D2 | J1-15, U1-4 |
| ☐ | LP_D2 | U1-16, J4-4 |
| ☐ | PRN_D3 | J1-16, U1-5 |
| ☐ | LP_D3 | U1-15, J4-5 |
| ☐ | PRN_D4 | J1-17, U1-6 |
| ☐ | LP_D4 | U1-14, J4-6 |
| ☐ | PRN_D5 | J1-18, U1-7 |
| ☐ | LP_D5 | U1-13, J4-7 |
| ☐ | PRN_D6 | J1-19, U1-8 |
| ☐ | LP_D6 | U1-12, J4-8 |
| ☐ | PRN_D7 | J1-20, U1-9 |
| ☐ | LP_D7 | U1-11, J4-9 |
| ☐ | PRN_STB_N | J1-21, U2-2 |
| ☐ | LP_STB_N | J4-1, U2-18 |
| ☐ | LP_ACK | U3-3, J4-10, R19 |
| ☐ | PRN_ACK_N | J1-22, U3-2 |
| ☐ | LP_BUSY | U3-5, J4-11, R20 |
| ☐ | PRN_BUSY | J1-23, U3-4 |
| ☐ | LP_PE | U3-7, J4-12, R21 |
| ☐ | PRN_PE | J1-24, U3-6 |
| ☐ | LP_SEL | U3-9, J4-13, R22 |
| ☐ | PRN_SEL | J1-25, U3-10 |
| ☐ | LP_AFD | J4-14, R23 |
| ☐ | LP_INIT | J4-16, R24 |

**Teste:** `PR#2` e `PRINT "OLA"`. Sem impressora ligada, o `PR#2` fica esperando; o reset (KEY0) recupera.

# Etapa 5: ESP-01

O ESP-01 trabalha **só em 3,3 V** e puxa picos de mais de 300 mA quando transmite. Por isso tem um regulador próprio (U5), ligado nos 5 V, em vez de usar os 3,3 V da DE1.

| Feito | Alimentação | Pinos |
|:-:|---|---|
| ☐ | +5V | U5-3, C12 |
| ☐ | GND | J2-GND, U5-1, C12, C13 (-), C14 |

| Feito | Sinal | Ligar entre si |
|:-:|---|---|
| ☐ | +3V3_E | J2-VCC, U5-2, R25, R26, R27, R28, C13 (+), C14 |
| ☐ | E_EN | J2-CH_PD, R25 |
| ☐ | ESP_RST_N | J1-6, J2-RST, R26 |
| ☐ | ESP_IO0 | J1-3, J2-GPIO0, R27 |
| ☐ | E_IO2 | J2-GPIO2, R28 |
| ☐ | ESP_RXD | J1-1, R29 |
| ☐ | E_RXD | J2-RXD, R29 |
| ☐ | E_TXD | J2-TXD, R30 |
| ☐ | ESP_TXD | J1-2, R30 |

Visto de frente, com a letra virada para você, o LD1117V33 tem os pinos **1 terra, 2 saída, 3 entrada**. A aba de metal é a saída: não a encoste no terra.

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
3. Abra `esp8266\grava_esp01_v1.02.bat` e espere terminar.
4. **Baixe a SW8.** O ESP-01 reinicia e começa a trabalhar.

Em uns 20 segundos aparece no celular a rede **AP2E-REDE**. Entre nela e abra `http://192.168.4.1`: a página deve dizer "FPGA: respondendo". Escolha a sua rede ali mesmo.

# Reserva

| Feito | Alimentação | Pinos |
|:-:|---|---|
| ☐ | +3V3 | J7-1 |
| ☐ | GND | J7-6 |

| Feito | Sinal | Ligar entre si |
|:-:|---|---|
| ☐ | RES_4 | J1-4, J7-2 |
| ☐ | RES_5 | J1-5, J7-3 |
| ☐ | RES_9 | J1-9, J7-4 |
| ☐ | RES_10 | J1-10, J7-5 |

Quatro pinos livres da FPGA e as alimentações, numa barra J7 de 6 pinos. Opcional.

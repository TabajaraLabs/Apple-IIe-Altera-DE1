---
title: "Apple IIe na Altera DE1 — LEIA-ME v1.20"
date: "25/12/2026"
---

# Estado

**Funcionando na placa** em 25/12 (projeto da FPGA v1.20, gravado na memória de configuração).

- **Super Serial Card no slot 1** (v1.17): testada pela RS-232 da placa, da ROM original até o PC
- **Pro Grappler no slot 2** (v1.17): a ROM original imprime numa impressora fingida dentro da FPGA. Falta uma impressora de verdade
- **Mouse no slot 5** (v1.17), junto com a Appli-Card e sem chave: o programa responde ao BASIC e o CP/M continua dando boot. Falta ligar um mouse
- **Joystick com 558** (v1.17): o circuito na FPGA está pronto. Falta a plaquinha
- **Esquema da placa de expansão** (v1.02): `placa_gpio/`, verificado no KiCad sem erros elétricos. **Ainda não montado**
- **Aceleração a 3,58 MHz** (v1.15), pela chave SW6. Testada por software (3,4 vezes mais rápido em BASIC) e pela chave
- **Uthernet II no slot 3** (v1.16), agora **com o ESP-01** (v1.18): o lado do Apple está testado na placa; a ligação com o ESP-01 passou na simulação. Falta provar com o módulo de verdade
- **Cassete** (v1.16): grava pela LINE OUT e lê pela LINE IN. Ainda sem teste com áudio
- **Disk II no slot 6** (v1.13): 2 drives, com imagens `.DSK`, `.DO` e `.PO` do cartão SD ou da flash da placa. Leitura e gravação testadas na placa: o COPYFRMT formatou e copiou um disco inteiro para uma área livre do cartão, e os 280 blocos conferiram
- **CP/M 2.2 na Appli-Card** (v1.13): o StarCard Disk 1 dá boot, `DIR` e `STAT` rodam e o WordStar abre (só vi a tela inicial)
- **Mockingboard com fala no slot 4** (v1.10 e v1.11): passou inteira no MB-audit v1.61 (6522, AY, dois SSI263 e reset). Volume acertado na v1.19 e aprovado de ouvido: um canal no máximo soa como o bip do alto-falante
- **RamWorks III de 8 MB** (v1.09), na SDRAM da DE1: os 127 bancos extras foram gravados e conferidos na placa sem nenhum erro
- **Boot do ProDOS pelo cartão SD**, com dois discos rígidos no slot 7
- Vídeo VGA (fundo preto também no verde e no âmbar, v1.20), teclado PS/2 e depuração serial (até 460800 bps)
- **Janela de troca de disco** nos botões KEY3 e KEY2
- v1.07: corrigido o `CARTAO SD, ERRO 1` quando o reboot cortava uma leitura do cartão (testado na placa)
- **Gravação no disco** (v1.08), testada na placa. Não reinicie com o LED de gravação aceso: o bloco pode se perder. Guarde cópia das imagens no PC
- Falta testar os botões, os LEDs novos e as teclas especiais
- **Som** (v1.19): o codec usava +6 dB de ganho e cortava as pontas da onda; agora sai em 0 dB, sem distorção

- Elementos lógicos: 16.600 de 18.752 (89 %)
- Memória interna: 158.464 bits (66 %)
- **As ROMs agora ficam na flash da DE1.** Sem elas a máquina não liga (ver Flash)
- **Liga sozinha como Apple** (v1.14): o projeto está na memória de configuração da DE1 (EPCS4), gravado e conferido. Falta a prova de desligar e ligar
- Arquivos: `quartus/output_files/apple2e_de1.jic` (definitivo, na EPCS4) e `apple2e_de1.sof` (temporário, some ao desligar)

# Discos

Cartão em FAT32, com as imagens na raiz. O arquivo decide em que tipo de drive entra:

| Arquivo | Vai para | Quantos |
|---|---|---|
| `.HDV`, e `.PO` ou `.IMG` maiores que 140 KB | HD, slot 7 | 8 |
| `.DSK` e `.DO` de 140 KB | disquete, slot 6 | 24 no total |
| `.PO` e `.IMG` de 140 KB | disquete, slot 6 | (idem) |

- Tamanho exato do disquete: 143.360 bytes. `.PO` usa a ordem do ProDOS; os outros, a do DOS 3.3. `.NIB`, `.NIC`, `.WOZ` e `.2MG` não servem.
- `.NIC` pode ser convertido em `.DSK` com `ferramentas/nic2dsk_v1.01.py`.
- Arquivo marcado como "somente leitura" no Windows vira disquete protegido contra gravação.
- Cada arquivo precisa estar contíguo (copie para um cartão recém-formatado). Os fragmentados e os começados por `_` ficam de fora.
- Dos HDs, só os primeiros 32 MB são usados (limite do ProDOS).

Ao ligar, o HD 1 (S7,D1) recebe `DISCO1` e o HD 2 (S7,D2) recebe `DISCO2`. Sem esses nomes, valem as imagens na ordem do cartão. Os disquetes começam vazios.

## Como trocar de disco

1. Aperte **KEY3** (drive 1) ou **KEY2** (drive 2). O Apple para e a janela aparece.
2. Mova a barra com as **setas** ou apertando de novo o mesmo botão. As teclas **1 a 9** vão direto ao item. Acima de 16 imagens, a janela tem duas páginas.
3. **Enter** confirma; **Esc** sai sem trocar.

A janela mostra o tipo de cada imagem: `HD`, `5,25` (disquete do cartão) ou `FLASH` (disquete gravado na placa). O `*` marca as que estão no drive.

**Para dar boot num disquete:** escolha-o no KEY3 e aperte **KEY1**. A partida segue a última escolha do drive 1, seja disquete ou HD. No BASIC, `PR#6` também serve.

Num programa, `POKE 49407,n` escolhe a imagem da linha n+1 no drive 1; some 128 para o drive 2.

## Discos na flash

São fixos e protegidos contra gravação. Aparecem no fim da lista, mesmo sem cartão:

| Disco | Conteúdo |
|---|---|
| STARCPM1 | StarCard Disk 1, CP/M 2.2 da Appli-Card (dá boot) |
| STARCPM2 | StarCard Disk 2, drivers e configuração |
| WORDSTAR | WordStar 3.0. É do CP/M da Microsoft: não dá boot, mas funciona no drive B |
| TURBOPAS | Turbo Pascal 3.01A. Também não dá boot (não testado no drive B) |
| MOCKING1, MOCKING2 | discos da Mockingboard |
| DIAGIIE | diagnóstico do Apple IIe 2.1 (não testado) |
| PCPIPRO1, PCPIPRO2 | PCPI ProDOS. O disco 1 não traz o arquivo `PRODOS`; sem ele o boot responde `UNABLE TO LOAD PRODOS` |
| FALATABA | a Mockingboard fala "Tabajara Labs" ao dar boot |

Os discos da Appli-Card são idênticos aos do arquivo `Discos_Appli-Card.rar`.

## Como funciona o Disk II

A trilha atual de cada drive fica na memória da FPGA, e os bytes codificados do disquete são gerados na hora. Quando o programa chega a outra trilha, o Apple para por alguns milésimos de segundo enquanto ela é trazida. A trilha alterada volta ao cartão antes de outra entrar, ou 1 segundo depois de o motor parar. **Espere o display voltar a AP2E antes de desligar a placa.**

Discos com proteção contra cópia não funcionam, porque o `.DSK` só guarda os setores normais.

Mensagem `CARTAO SD, ERRO n`: 1 sem resposta do cartão; 2 e 3 falha na inicialização; 4 erro de leitura; 5 não é FAT32; 6 só há imagens fragmentadas; 7 nenhuma imagem; 8 disco sem boot. Com erro no cartão, os disquetes da flash continuam disponíveis no KEY3.

# O que o Apple tem

- Apple IIe Enhanced: 65C02, 40/80 colunas, gráficos, double hi-res
- **RamWorks III com 8 MB** (ver abaixo)
- Vídeo VGA de 31 kHz (o sinal original de 15 kHz passa por um duplicador de linhas), teclado PS/2, som pela LINE OUT
- Super Serial Card no slot 1
- Pro Grappler no slot 2
- Mockingboard no slot 4, em estéreo, com fala (dois SSI263)
- Appli-Card (Z80) e mouse no slot 5
- Uthernet II no slot 3 (rede, com um ESP-01)
- Disk II no slot 6, com 2 drives
- Controlador de HD no slot 7 (cartão SD)

Impressora, mouse, joystick e rede dependem da placa de expansão (ver abaixo).

# Aceleração

**SW6 para cima: 3,58 MHz. Para baixo: 1 MHz.** Pode mudar com a máquina ligada.

O que corre a 3,58 MHz é o código e os dados na RAM principal e auxiliar e nas ROMs do Apple. Medido com o timer da Mockingboard: 3,5 vezes mais rápido. O resto continua a 1 MHz, porque precisa:

| Situação | Volta a 1 MHz |
|---|---|
| Acesso a cartões, teclado e chaves de vídeo | só no acesso |
| Bancos extras da RamWorks | só no acesso |
| Disquete girando | o tempo todo |
| Alto-falante | por 16 ms |
| Paddles e cassete | por 4 ms |
| Mockingboard | por 128 ciclos |

Programas podem controlar por `$C074`, como na TransWarp: `POKE 49268,1` volta a 1 MHz e `POKE 49268,0` devolve o controle à chave. `POKE 49268,128` liga a aceleração mesmo com a chave desligada. O reset tira o bloqueio do valor 1.

- O Total Replay volta sozinho a 1 MHz por esse registrador.
- O **MB-audit só passa a 1 MHz**: ele mede o timer com laços de espera longos. O mesmo se espera de qualquer programa que conte ciclos.

# Super Serial Card (slot 1)

ROM original da Apple, 6551 recriado na FPGA. Chaves fixas em 9600 bps, 8 bits, sem paridade, modo de comunicação.

A porta RS-232 da DE1 é uma só, e normalmente é do depurador. Para entregá-la à Super Serial:

- **SW7 para cima**. Se ela já estava para cima ao ligar, baixe e suba de novo: ela só vale depois de passar por baixo.
- Ou, num programa, `POKE 49311,2`; `POKE 49311,0` devolve ao depurador. O reset também devolve.

Enquanto a porta é da Super Serial, o depurador não responde. O sinal CTS não está ligado. Outras velocidades: a ROM aceita o comando `Ctrl+A` *n* `B`.

# Pro Grappler (slot 2)

ROM original 2.1, com os 16 bancos e a RAM de 2 KB, conforme o levantamento feito no projeto UltraGrappler. Chaves DIP todas em OFF (modo transparente). Sem impressora ligada, `PR#2` fica esperando, como na placa de verdade; o reset recupera.

Para testar sem impressora: `POKE 49327,1` finge uma impressora pronta; `PEEK(49327)` conta os bytes enviados e `PEEK(49326)` mostra o último.

# Mouse (slot 5)

Mouse PS/2 comum, com a mesma interface de programa do AppleMouse II. A Appli-Card usa `$C0D0-$C0D7` e o mouse `$C0D8-$C0DF`; a página `$C500` é do mouse. **Não precisa de chave CP/M / mouse**: com o programa do mouse no slot, o StarCard Disk 1 continuou dando boot.

O programa é próprio (`sd/mouse5.s`), sem código da Apple. Programas que acessem o hardware do cartão original diretamente, sem passar pela ROM, não vão funcionar.

Teste no BASIC:

```
10 PR#5: PRINT CHR$(1): PR#0: IN#5
20 INPUT "";X,Y,B: PRINT X,Y,B: GOTO 20
```

# Joystick

Padrão do Apple IIe: até 4 eixos (2 joysticks) e 3 botões, com um 558 como na placa original. Os botões 0 e 1 somam-se às teclas Alt. Sem a placa de expansão, os eixos ficam no centro.

# Placa de expansão (GPIO_0)

Esquema: `placa_gpio/AP2E_GPIO_esquema_v1.02.pdf`; projeto KiCad em `placa_gpio/AP2E_GPIO/`. **A pinagem abaixo é a que está gravada na FPGA.**

| Pinos | Sinais |
|---|---|
| 1, 2 | ESP-01: RXD, TXD |
| 3, 6 | ESP-01: GPIO0, RST |
| 4, 5 | reserva |
| 7, 8 | mouse: relógio, dado |
| 9, 10 | reserva |
| 11, 12 | +5 V, terra |
| 13 a 20 | impressora: D0 a D7 |
| 21 a 25 | impressora: STROBE, ACK, BUSY, PE, SELECT |
| 26 | gatilho do 558 |
| 27, 28, 31, 32 | PDL0, PDL1, PDL2, PDL3 |
| 29, 30 | +3,3 V, terra |
| 33 a 35 | botões 0, 1 e 2 |
| 36 a 39 | annunciators AN0 a AN3 |
| 40 | strobe `$C040` |

**Os pinos da FPGA são de 3,3 V.** O esquema converte os níveis:

| Parte | Como |
|---|---|
| Dados e STROBE da impressora, gatilho, annunciators | 74HCT245 e 74HCT244 em 5 V |
| ACK, BUSY, PE, SELECT | 74HC4050 alimentado em 3,3 V |
| Mouse PS/2 | 2 BSS138 (ou um módulo conversor pronto) |
| Saídas do 558 | coletor aberto, puxadas a 3,3 V |
| Botões | divisor de 1k2 e 2k2 |

Conectores: DB9 (traseiro do IIe), soquete de 16 pinos (interno do IIe), DB25 com a pinagem do PC, mini-DIN do mouse e soquete de 2x4 para o ESP-01. O roteiro para montar em placa furadinha está em `placa_gpio/montagem_furadinha_v1.02.pdf`.

Dá para montar só uma parte: a FPGA reconhece a falta do joystick, do mouse e do ESP-01.

# Uthernet II (rede)

O Apple vê uma Uthernet II no slot 3 (`$C0B4-$C0B7`), que convive com as 80 colunas. A memória do W5100 fica numa sobra da SDRAM, e um **ESP-01** faz o Wi-Fi. O programa dele foi portado do da MasterEMU: TCP, UDP, DNS virtual e o modo de pacotes usado pelo Contiki, pelo ip65 e pelo ADTPro.

## Ligação com o ESP-01

O ESP-01 tem poucos pinos, então a conversa é só por TX e RX, a **2,857 Mbps**. Essa velocidade sai exata dos dois lados (80 MHz / 28 no ESP e 14,2857 MHz / 5 na FPGA). Na simulação dá 266 KB por segundo, mais do que o Apple consegue consumir.

| ESP-01 | Pino do GPIO_0 | Observação |
|---|---|---|
| RXD | 1 | com 220 ohms em série |
| TXD | 2 | com 220 ohms em série |
| GPIO0 | 3 | 10k para 3,3 V |
| RST | 6 | 10k para 3,3 V |
| CH_PD | | 10k para 3,3 V |
| GPIO2 | | 10k para 3,3 V |
| VCC | | 3,3 V do regulador LD1117V33, alimentado pelo pino 11 |
| GND | 12 | terra |

**O ESP-01 não suporta 5 V.** O esquema e o roteiro de montagem estão em `placa_gpio/`. Servem o ESP-01 azul (512 KB), o preto e o ESP-01S (1 MB).

## Gravar o programa no ESP-01

A FPGA grava o ESP-01 pela RS-232 da placa. Não precisa de adaptador.

1. Feche a ponte serial, para soltar a COM9.
2. Baixe a **SW8** e depois suba. A FPGA reinicia o ESP-01 em modo de gravação e liga a RS-232 nele.
3. Abra `esp8266\grava_esp01_v1.02.bat` e espere terminar.
4. Baixe a SW8. O ESP-01 reinicia normalmente.

A SW8 só vale depois de passar por baixo, como a SW7.

## Escolher a rede

1. Sem rede gravada, em 20 segundos o ESP-01 cria a rede **AP2E-REDE**. Entre nela pelo celular e abra `http://192.168.4.1`.
2. Escolha a sua rede e digite a senha.
3. A página também mostra se a FPGA está respondendo e o registro do que aconteceu, com as falhas da serial.

# Cassete

- **SAVE**: ligue a LINE OUT na entrada do gravador ou do celular. O mesmo sinal sai na caixa de som.
- **LOAD**: ligue a saída de fone do aparelho na LINE IN, com o volume alto.

# RamWorks III

O Apple tem os 64 KB principais e até 128 bancos de 64 KB de memória auxiliar. O banco se escolhe escrevendo o número (0 a 127) em `$C073` (`$C071`, `$C075` e `$C077` também valem), e o reset volta ao banco 0.

- Banco 0: a auxiliar normal do IIe (na SRAM). É a única que o vídeo mostra, então 80 colunas e double hi-res não mudam.
- Bancos 1 a 127: na SDRAM. O bit 7 é ignorado (o banco 128 é o próprio banco 0), que é como os programas descobrem o tamanho.

O teste da placa está em `sim/ramworks_teste.s` (carregar em `$1000` pela serial e `CALL 4096` no BASIC; leva uns 4 minutos). Grava e confere `$0200-$BFFF` dos 127 bancos, confere o banco 0 e a área `$D000-$FFFF`. Resultado: `$09 = $AA` (terminou), `$07/$08` = erros, `$1B` = erros do banco 0 e da área alta.

Ainda não testei com programas que usam a RamWorks (AppleWorks, discos em RAM).

# Mockingboard

Dois 6522 e dois AY-3-8913, no slot 4. O AY em `$C400` sai no canal esquerdo e o AY em `$C480` no direito; o alto-falante do Apple sai nos dois. As chaves SW5-SW4 controlam o volume de tudo. O reset do Apple cala a placa.

Níveis da mistura (v1.19), medidos em `sim/tb_audio_mix.vhd`:

| Fonte | Pico da saída (máximo 32.767) |
|:--------------------------------|:------------------|
| Alto-falante | 24.900 |
| AY, um canal no volume 15 | 25.700 |
| AY, três canais no volume 12 | 26.500 |
| AY, três canais no volume 15 | 32.767 |
| Fala no máximo | 31.200 |

Acima de 3/4 da escala o som cresce 8 vezes mais devagar, para os canais somados não distorcerem à toa. Só os três canais no volume 15 ao mesmo tempo ainda encostam no fim da escala.

O circuito veio do núcleo original (via6522 e YM2149). O projeto da Mockingboard Pico serviu de gabarito: dele vieram os testes e as regras que o VHDL não seguia.

| Correção | Quem acusou |
|---|---|
| A 6522 trabalha na fase real do barramento | testes dos Timers 1 e 2 |
| Porta A devolve o que foi escrito nos bits de saída, e `$FF` fora do modo de leitura do AY | regra do firmware da Pico |
| Depois do reset do AY não há registrador selecionado | MB-audit 21:13 |
| O 65C02 não faz leitura falsa em `STA (zp),Y` (correção no processador, `src/R65Cx2.vhd`) | MB-audit 41:01 |
| O reset do Apple preserva contadores, latches e o registrador de deslocamento da 6522 | MB-audit 13:F1 |

Resultados na placa: Timer 2, 4.000 leituras certas em 4.000; Timer 1, todas certas nos 15 valores; MB-audit, `Reset tests passed`.

## Fala (SSI263)

São dois sintetizadores: o de `$C420` sai na esquerda e o de `$C440` na direita (`$C460` escreve nos dois). O circuito é uma versão em ponto fixo do modelo `ssi263-speech` (Tamas Geczy, licença MIT), o mesmo da Mockingboard Pico, com a fonte de voz da própria Pico. Um só motor de cálculo atende os dois chips em revezamento.

- O tempo de cada fonema é exato, em ciclos do Apple.
- Comparado com o programa em C, amostra por amostra: correlação 0,9999 com tom fixo.
- Diferenças conhecidas: o deslizamento de tom é arredondado (cerca de 2 %), a portadora residual de -60 dB ficou de fora e as consoantes de estouro soltam no tempo do chip, sem olhar o fonema seguinte como faz a versão da Pico.
- O reset do Apple cala a fala.

Exemplo em BASIC: `fala tabajaralabs/fala_tabajara_v1.01.bas` diz "Tabajara Labs", com o fonema e o tom de cada som nos `DATA`. Na pasta do projeto há também o disquete ProDOS bootável, em `.po` e `.dsk`.

Tabelas: `ferramentas/gera_ssi263_tab_v1.01.py` gera `src/ssi263_tab.vhd` a partir de `ssi263_defaults.h`.

Para rodar o MB-audit: no BASIC, copie `sim/mockingboard/mb-audit_serial_v1.01.txt` para `envio` (leva pouco mais de 1 minuto) e digite `CALL 8192`. Quando ele pedir, aperte KEY0.

# Appli-Card

É o mesmo funcionamento da Appli-Card da PCPI e do seu Appli-Clone: um computador Z80 completo que conversa com o Apple por duas "caixas de correio" de um byte. Endereços do slot 5:

| Endereço | Função |
|---|---|
| `$C0D0` | lê o byte vindo do Z80 |
| `$C0D1` | escreve um byte para o Z80 |
| `$C0D2` | bit 7 = 1: o Z80 ainda não leu o último byte |
| `$C0D3` | bit 7 = 1: há byte do Z80 esperando |
| `$C0D5` | qualquer acesso reseta o Z80 |

- **Z80 a 14,3 MHz**, cerca de 10 MHz efetivos por causa das esperas pela memória. A placa original trabalha a 6 MHz.
- **384 KB**, em 6 bancos (0 a 5), na parte livre da SRAM. O registrador de banco aceita 8; os bancos 6 e 7 ficam vazios. Para o `RDSK512.DVR`, configurar 5 bancos.
- **ROM de boot** da PCPI com o laço de comandos idêntico. Tirei só os testes de partida a frio e o teste de memória que começa após 2 minutos parado, para economizar lógica.
- O reset do Apple também reseta o Z80; a memória dele se conserva.

Teste na placa (`sim/applicard/`): o Z80 gravou e conferiu os 6 bancos 8 vezes, com o 6502 gravando e conferindo a memória dele ao mesmo tempo. Zero erros nos dois.

O **CP/M 2.2** roda (StarCard Disk 1). Os discos do CP/M da Microsoft respondem `CAN'T FIND Z80 SOFTCARD` no boot: aquele sistema é de outra placa. Os arquivos deles podem ser lidos no drive B.

# Controles da placa

Botões da esquerda para a direita:

| Botão | Função | LEDs em cima |
|---|---|---|
| KEY3 | janela dos discos do drive 1 | leitura e gravação do drive 1 |
| KEY2 | janela dos discos do drive 2 | leitura e gravação do drive 2 |
| KEY1 | reboot: partida a frio (como desligar e ligar) | apagados |
| KEY0 | reset (Ctrl+Reset) | apagados |

**Display:** mostra `AP2E`. Com um disquete girando, mostra a trilha do drive 1 e a do drive 2 (por exemplo, `00 13`). O ponto entre elas não é possível: os pontos do display da DE1 não estão ligados à FPGA.

Os botões 0 e 1 do joystick também ficam nas teclas Alt do teclado (maçã aberta e maçã fechada).

| Chave | Função |
|---|---|
| SW1-SW0 | 00 colorido, 01 preto e branco, 10 verde, 11 âmbar |
| SW3-SW2 | Paleta de cores: 00 NTSC, 01 Apple IIgs, 10 AppleWin, 11 original do núcleo. Só muda gráficos coloridos, com SW1-SW0 em 00 |
| SW5-SW4 | Volume: 00 máximo, 01 médio, 10 baixo, 11 mudo |
| SW6 | Para cima 3,58 MHz, para baixo 1 MHz |
| SW7 | Para cima, a RS-232 é da Super Serial; para baixo, do depurador |
| SW8 | Para cima, grava o ESP-01 pela RS-232; para baixo, uso normal |

Chave RUN/PROG em **RUN**. Em PROG o Quartus responde "JTAG chain broken".

# Depuração serial

Com a SW7 ou a SW8 para cima, a porta pode estar com a Super Serial ou com o ESP-01, e o depurador não responde.

Cabo da COM9 na porta RS-232 da placa. Abra `Documents\Claude\pontes\ponte_serial_de1_v2.bat`. O que se digitar na janela vai para a placa; o registro fica em `serial.log` na pasta do projeto. Arquivos `.txt` colocados em `envio\` são enviados sozinhos.

| Comando | Função |
|---|---|
| `V` | Versão |
| `S` | PC, SP, P, Y, X, A e chaves de software |
| `M00400` | 16 bytes da RAM principal a partir de $0400 |
| `M10400` | O mesmo na RAM auxiliar (1 na frente) |
| `P004` | Página de 256 bytes ($0400); `P104` na auxiliar |
| `W00300:A9 C1` | Escreve bytes |
| `K03` | Digita a tecla de código ASCII 03 (Ctrl+C) |
| `"PRINT 1` | Digita o texto e Return |
| `R` / `C` | Reset / partida a frio |
| `B6` / `B5` / `B0` | 460800 / 230400 / 115200 bps |

Depois de `B6` ou `B5`, mande `V` em até 8 segundos. Sem isso a placa volta sozinha a 115200.

# Gravação definitiva da FPGA

A FPGA da DE1 guarda o projeto em memória volátil e a perde sem energia. Ao ligar, ela copia o projeto da EPCS4, uma memória de 4 Mbit ao lado dela. A compilação já gera o arquivo `.jic`. Para gravar, com a chave em **RUN**: programador do Quartus em JTAG, opções `ipv` (25 segundos). Depois é preciso desligar e ligar, ou carregar o `.sof`.

A cada versão nova, o `.sof` serve para testar; o `.jic` só entra quando ela estiver boa.

# Flash

| Endereço | Conteúdo |
|---|---|
| `000000` | ROM do Apple IIe (`$C000-$FFFF`) |
| `004100`, `004200`, `004500` a `004700` | páginas `$Cn00` dos slots 1, 2, 5, 6 e 7 |
| `005800` | driver do slot 7 (`$C800`) |
| `006000` | programa de partida (lê o cartão e monta a lista) |
| `008000` | lista dos discos da flash |
| `010000` | Pro Grappler, 16 bancos de 2 KB |
| `018000`, `018800` | ROMs `$C800` da Super Serial e do mouse |
| n x `040000` | disco n (1 a 15) |

Para regravar com a máquina funcionando: carregar `gravador/gravaflash_v1.01.s` em `$1000` pela serial, dar `CALL 4096` e usar `gravador/gravaflash_v1.01.py`. Um disco leva cerca de 70 segundos. Se a flash for apagada, grave antes a FPGA com `gravador/quartus/output_files/apple2e_de1.sof`, que tem a ROM dentro dela.

# ROMs

O `ferramentas/prepara_roms_v1.02.py` reconhece os dumps postos em `roms/` pelo conteúdo, com qualquer nome, e gera o que depende deles. A lista está em `roms/LEIA-ME.md`.

# Arquivos

| Parte | Arquivo |
|---|---|
| Topo da DE1 | `src/de1_apple2e.vhd` |
| Depuração serial | `src/dbg_serial.vhd` (teste: `sim/tb_dbg_serial.vhd`) |
| Disk II (slot 6) | `src/floppy.vhd` (testes: `sim/floppy/`) |
| Disco (slot 7) | `src/disk_card.vhd`, `src/sd_spi.vhd` |
| Flash | `src/flash_ctl.vhd`, `src/flash_port.vhd`; `gravador/` |
| RamWorks III (SDRAM) | `src/sdram_aux.vhd` (teste: `sim/tb_sdram_aux.vhd`; na placa: `sim/ramworks_teste.s`) |
| Mockingboard (slot 4) | `src/mockingboard.vhd`, `src/via6522.vhd`, `src/YM2149.vhd`, `src/ssi263x2.vhd`, `src/ssi263_tab.vhd` (testes: `sim/tb_ssi263.vhd`, `sim/tb_mockingboard.vhd`; na placa: `sim/mockingboard/`) |
| Appli-Card (slot 5) | `src/appli_card.vhd`, `src/appli_rom.vhd` (`ferramentas/gera_rom_applicard_v1.02.py`), `src/T80*.vhd` (testes: `sim/tb_appli_card.vhd`, `sim/applicard/`) |
| Uthernet II (slot 3) | `src/uthernet.vhd`, `src/esp_uart.vhd` (testes: `sim/uthernet/`); ESP-01: `esp8266/ap2e_rede/` |
| Super Serial (slot 1) | `src/ssc.vhd`, `roms/ssc_341-0065.bin` |
| Pro Grappler (slot 2) | `src/grappler.vhd`, `roms/prograppler_2.1.bin` |
| Mouse (slot 5) | `src/mouse_ps2.vhd`, `src/mouse_card.vhd`, `sd/mouse5.s` (testes: `sim/tb_ssc_mouse.vhd`, `sd/test_mouse5.py`) |
| Joystick | `src/joystick.vhd` |
| Placa de expansão | `placa_gpio/` |
| Aceleração | `src/apple2.vhd` (teste: `sim/turbo/`) |
| Mistura do som | `src/audio_mix.vhd` |
| Janela de escolha | `src/disk_menu.vhd`, `src/menu_font.vhd` (teste: `sim/tb_disk_menu.vhd`) |
| Programa do slot 7 | `sd/slot7.s` → `gravador/monta_sistema_v1.02.py` → flash; teste `sd/test_slot7.py` |
| Teste simples do cartão | `sd/sdtest.s` |
| Duplicador de linhas VGA | `src/scandoubler_de1.vhd` |
| Apple IIe | `src/apple2.vhd` e módulos |
| Versão anterior | `arquivo/` |

Z80: T80 de Daniel Wallner e outros, na versão do OCM/MSX para a DE1.

Origem do núcleo: github.com/gyurco/apple2efpga (S. Edwards e G. Szombathelyi, GPL v3).

# Próximas etapas

| Etapa | Conteúdo |
|---|---|
| 1 | Testar na bancada: desligar e ligar, som, janela de disco, LEDs, display e teclas especiais |
| 2 | Montar a placa furadinha e testar rede, mouse, impressora e joystick |
| 3 | Desenhar a placa definitiva para fabricar |
| 4 | Otimizações: 7,16 MHz e RamWorks mais rápida |
| 5 | Trocar os blocos do núcleo pelos do esquema |

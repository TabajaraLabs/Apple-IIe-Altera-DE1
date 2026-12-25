![Apple IIe na Altera DE1](imagens/banner.png)

Um **Apple IIe Enhanced completo na placa Terasic/Altera DE1** (Cyclone II EP2C20), ligado direto no monitor VGA e no teclado PS/2. Os sete slots e o slot auxiliar estão ocupados com as placas que todo mundo queria ter em 1985, mais disco rígido em cartão SD e rede.

Liga sozinho como Apple: o projeto fica na memória de configuração da placa.

![Slots ocupados](imagens/slots.png)

> **Projeto em andamento, versão 1.20 (25/12/2026).** O que está marcado como "falta provar" na tabela abaixo ainda não foi testado com o aparelho de verdade.

## O que já funciona

| Parte | Situação |
|---|---|
| 65C02, 128 KB, 80 colunas, double hi-res, VGA, teclado PS/2 | ✅ funciona |
| Aceleração a 3,58 MHz | ✅ testada por software; falta provar a chave SW6 |
| RamWorks III de 8 MB | ✅ 127 bancos gravados e conferidos sem erro |
| Mockingboard com fala | ✅ passa no MB-audit completo; som conferido de ouvido |
| Appli-Card (CP/M 2.2) | ✅ dá boot e roda programas |
| Disk II, leitura e gravação em `.DSK`, `.DO` e `.PO` | ✅ disco inteiro formatado, copiado e conferido |
| HD ProDOS em cartão SD (FAT32) | ✅ boot, leitura e gravação |
| Super Serial Card | ✅ transmite até o PC; recepção só em simulação |
| Pro Grappler | 🟡 a ROM imprime numa impressora simulada; falta uma de verdade |
| Mouse PS/2 | 🟡 a placa responde ao BASIC; falta ligar um mouse |
| Uthernet II | 🟡 lado do Apple testado; ligação com o ESP-01 simulada; falta provar com o módulo |
| Joystick padrão IIe, com 558 | 🟡 circuito pronto; falta a placa de expansão |
| Cassete | 🟡 pronto; falta testar com áudio |

## Destaques

- **Janela de troca de disco:** KEY3 e KEY2 param o Apple e mostram as imagens do cartão. Escolha com as setas e Enter.
- **Display de 7 segmentos:** mostra `AP2E` e, com o disquete girando, as trilhas dos dois drives.
- **LEDs de leitura e gravação** sobre o botão de cada drive.
- **Mouse e CP/M no mesmo slot 5**, sem chave.
- **Aceleração cuidadosa:** disquete, alto-falante, joystick e Mockingboard voltam sozinhos a 1 MHz.
- **Wi-Fi com um ESP-01**, por apenas dois fios a 2,86 Mbps. A própria DE1 grava o programa nele, sem adaptador.
- **Depuração pela RS-232:** ler e escrever a memória, ver os registradores e digitar no Apple a partir do PC, com a máquina rodando.
- **Fala do SSI263** em ponto fixo, com um só multiplicador atendendo às duas vozes.

## O que é preciso

| Item | Para quê |
|---|---|
| Placa Terasic/Altera **DE1** (a original, com Cyclone II) | tudo |
| Quartus II 13.0 SP1 (Web Edition), a última com Cyclone II | compilar e gravar |
| Monitor VGA e teclado PS/2 | usar |
| Cartão SD em FAT32 | HD e disquetes |
| Cabo serial RS-232 | gravar a flash e depurar |
| Python 3 com `pyserial`, e o [cc65](https://cc65.github.io) | preparar a flash |

**As ROMs não acompanham o projeto.** Você precisa das suas; a lista está em [roms/LEIA-ME.md](roms/LEIA-ME.md).

## Como montar

**1. Prepare as ROMs.** Jogue os seus dumps em `roms/`, com qualquer nome, até dentro de `.zip`. Na raiz do projeto, rode:

```bash
python3 ferramentas/prepara_roms_v1.02.py
```

O programa reconhece cada ROM pelo conteúdo, arruma tudo e diz se faltou alguma.

**2. Compile.** Abra no Quartus `gravador/quartus/apple2e_de1.qpf` e `quartus/apple2e_de1.qpf`. O primeiro é um Apple mínimo, com a ROM dentro da FPGA, que serve só para gravar a flash.

**3. Grave a flash** (só na primeira vez). Carregue o `.sof` do gravador, ligue o cabo serial e abra a ponte:

```bash
ferramentas\ponte\ponte_de1_v1.01.bat COM9
```

Com o Apple no BASIC, em outra janela:

```bash
ca65 gravador/gravaflash_v1.01.s -o gf.o
ld65 -t none -S 0x1000 -o gravador/residente.bin gf.o
python3 gravador/carrega_residente_v1.01.py
python3 gravador/gravaflash_v1.01.py id
python3 gravador/gravaflash_v1.01.py grava 0 gravador/sistema.bin 10000 gravador/placas.bin
```

Cada linha deve terminar com `diferencas: 0`.

**4. Carregue o Apple.** Use `quartus/output_files/apple2e_de1.sof` para experimentar. Para ficar definitivo, grave o `.jic` com as opções *Program/Verify*, deixando a chave da placa em **RUN**, e desligue e ligue a DE1.

**5. Prepare o cartão.** Formate em FAT32 e copie as imagens para a raiz: `.HDV` para o HD; `.DSK`, `.DO` ou `.PO` de 140 KB para disquete.

## Controles

| Controle | Função |
|---|---|
| KEY3 / KEY2 | escolher o disco do drive 1 / drive 2 |
| KEY1 | desligar e ligar |
| KEY0 | reset |
| SW1-SW0 | 00 cor, 01 preto e branco, 10 verde, 11 âmbar |
| SW3-SW2 | paleta (só em gráficos coloridos) |
| SW5-SW4 | volume |
| SW6 | para cima, 3,58 MHz |
| SW7 | para cima, a RS-232 é da Super Serial; para baixo, do depurador |
| SW8 | para cima, grava o ESP-01 pela RS-232 |

O manual completo, com cada placa em detalhe, está em **[LEIA-ME_v1.20.md](LEIA-ME_v1.20.md)** (também em [PDF](LEIA-ME_v1.20.pdf)).

## Placa de expansão

Vai no conector GPIO_0 e traz um ESP-01 (Wi-Fi), impressora paralela (DB25), mouse PS/2 e joystick (DB9 do IIe e soquete interno de 16 pinos). Pode ser montada em placa furadinha, por etapas, com o [roteiro fio a fio](placa_gpio/montagem_furadinha_v1.02.md).

![Esquema da placa de expansão](imagens/placa_gpio_esquema.png)

O esquema passou na verificação elétrica do KiCad, mas **a placa ainda não foi montada nem testada**.

## Pastas

| Pasta | Conteúdo |
|---|---|
| `src/` | VHDL do projeto, comentado |
| `quartus/` | projeto do Quartus |
| `sd/` | programas em 6502: driver do HD, partida pelo cartão e mouse |
| `gravador/` | gravação da flash e projeto de recuperação |
| `esp8266/` | programa da rede |
| `placa_gpio/` | esquema em KiCad e roteiro de montagem |
| `sim/` | testes em GHDL e na placa |
| `ferramentas/` | geradores e a ponte serial |
| `roms/` | lugar das suas ROMs |

Para quem quer ler o código, um bom começo é `src/de1_apple2e.vhd` (como tudo se liga) e `src/floppy.vhd` (um Disk II que calcula cada nibble na hora).

**Uso da FPGA:** 16.600 de 18.752 elementos lógicos (89 %) e 66 % da memória interna.

## Próximos passos

- Montar a placa de expansão e provar mouse, impressora, joystick e rede.
- Experimentar 7,16 MHz e acelerar a RamWorks.
- Trocar, aos poucos, os blocos do núcleo por outros feitos a partir do esquema original do IIe.

## Créditos

- **[apple2efpga](https://github.com/gyurco/apple2efpga)**, de Stephen Edwards e Gyorgy Szombathelyi: o núcleo do Apple IIe de onde o projeto partiu.
- **65C02:** Peter Wendrich e A. Daly. **T80 (Z80):** Daniel Wallner e outros. **YM2149:** MikeJ. **VIA 6522:** Gideon Zweijtzer. **Mockingboard:** W. Soltys. **PS/2:** ALSE.
- **ssi263-speech**, de Tamas Geczy (MIT): o modelo da fala.
- **MB-audit**, de Tom Charlesworth: o teste que pegou os erros da Mockingboard.

Apple, Pro Grappler, Appli-Card, Mockingboard, RamWorks, Uthernet e os demais nomes pertencem aos seus titulares. Este é um projeto de preservação e estudo, sem ligação com eles.

## Licença

**CC BY-NC 4.0** (uso não comercial) para a placa, os programas, os testes e os documentos de Tabajara Labs. O projeto da FPGA (`src/`, `quartus/` e as pastas iguais em `gravador/`) é **GPL v3**, porque parte de um núcleo sob essa licença. Detalhes em [LICENCA.md](LICENCA.md).

---

**Tabajara Labs** · [tabalabs.com.br](https://tabalabs.com.br)

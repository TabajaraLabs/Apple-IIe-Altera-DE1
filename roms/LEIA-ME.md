# ROMs

As ROMs são de terceiros e não vêm com o projeto. Use as suas:

1. Jogue os dumps nesta pasta, **com qualquer nome**. Valem `.bin`, `.rom`, `.mif`, arquivos `.zip` e subpastas.
2. Na raiz do projeto, rode:

```bash
python3 ferramentas/prepara_roms_v1.02.py
```

O programa reconhece cada ROM pelo conteúdo, junta as duas metades da ROM do IIe, desembaralha a EPROM da Pro Grappler, grava tudo com os nomes certos e gera o resto (`src/appli_rom.vhd`, `src/menu_font.vhd` e os binários da flash). Se faltar alguma, ele diz qual. Nenhum arquivo seu é apagado ou trocado.

## O que ele procura

| ROM | Tamanho | MD5 | Vira |
|----------------------------------|----------|----------------------------------------------|------------------------------|
| Apple IIe Enhanced, `$C000-$FFFF` | 16384 | `38063e08c778503fc03ecebb979769e9` | `apple2e.bin` |
| ou só a CD, 342-0304 | 8192 | `6b11018a14668a7e3904319d2097dddc` | metade da `apple2e.bin` |
| e a EF, 342-0303 | 8192 | `6ac9338f6972eea01604f90d9a581f18` | metade da `apple2e.bin` |
| Teclado do IIe, 341-0150 | 2048 | `331f3193947cce1d90f052d85c46ea95` | `keyboard.mif` |
| Vídeo do IIe Enhanced, 342-0273 | 4096 | `adedf4e4c2791323470ab40503fd6ae2` | `video.mif` |
| Boot do Disk II, 16 setores | 256 | `2020aa1413ff77fe29353f3ee72dc295` | `disk2_c600.bin` |
| Super Serial Card, 341-0065 | 2048 | `67c0d61ab0911183faf05270f881a97e` | `ssc_341-0065.bin` |
| Pro Grappler 2.1, dump direto da EPROM | 32768 | `f16403d2c24d5a6120e7cbf48a5f1546` | `prograppler_2.1.bin` |
| ou já desembaralhada | 32768 | `9946320621b9da8d9ca6309b41423946` | `prograppler_2.1.bin` |
| Appli-Card da PCPI | 2048 | `ea02b3b223db5754909f6ab215c15d0a` | `pcpi_original_v1.01.bin` |

## A minha ROM é de outra versão

O programa não vai reconhecê-la. Dê a ela o nome da última coluna, e ele a usa com um aviso, desde que o tamanho esteja certo. A Appli-Card é a exceção: o gerador só aceita a versão da tabela.

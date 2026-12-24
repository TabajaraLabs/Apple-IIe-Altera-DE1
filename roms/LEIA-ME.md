# ROMs

Esta pasta vem vazia de propósito: as ROMs são de terceiros. Coloque aqui as suas, com estes nomes:

| Arquivo | Conteúdo | Tamanho | MD5 da cópia usada no desenvolvimento |
|---|---|---|---|
| `apple2e.bin` | Apple IIe Enhanced: 342-0304 (`$C000`) seguida da 342-0303 (`$E000`) | 16384 | `38063e08c778503fc03ecebb979769e9` |
| `disk2_c600.bin` | ROM de boot do Disk II, 16 setores | 256 | `2020aa1413ff77fe29353f3ee72dc295` |
| `ssc_341-0065.bin` | Super Serial Card | 2048 | `67c0d61ab0911183faf05270f881a97e` |
| `prograppler_2.1.bin` | Pro Grappler 2.1, já desembaralhada (bancos em ordem) | 32768 | `9946320621b9da8d9ca6309b41423946` |
| `pcpi_original_v1.01.bin` | Appli-Card da PCPI | 2048 | `ea02b3b223db5754909f6ab215c15d0a` |
| `keyboard.mif` | ROM do teclado do IIe, no formato do núcleo apple2efpga | | `8c66241e11e2ce3df3e21453b1e04535` |
| `video.mif` | ROM de vídeo do IIe Enhanced, no formato do núcleo apple2efpga | | `a4bf3b6848d4e42faae76ed151ffb559` |

Depois, na raiz do projeto:

```bash
python3 ferramentas/prepara_roms_v1.01.py
```

O programa confere os arquivos e gera o que depende deles (`src/appli_rom.vhd`, `src/menu_font.vhd` e os binários da flash).

Na Pro Grappler, a EPROM tem linhas de endereço e de dados trocadas na placa. Um dump direto precisa ser desembaralhado: endereço `[0,1,3,2,4,5,7,6,8,9,10,11,13,14,12]` (bit lógico para pino) e D3 trocado com D4.

# Licença

Copyright (c) 2026 Tabajara Labs.

Este repositório tem **duas licenças**, conforme a pasta.

## 1. Conteúdo de Tabajara Labs: CC BY‑NC 4.0

Vale para a placa de expansão (`placa_gpio/`), o programa do ESP8266 (`esp8266/`), os programas em 6502 (`sd/`), os testes (`sim/`), as ferramentas (`ferramentas/`, `gravador/*.py`, `gravador/*.s`), as imagens e os documentos: **Creative Commons Atribuição‑NãoComercial 4.0 Internacional**, <https://creativecommons.org/licenses/by-nc/4.0/deed.pt-br>. O texto legal completo está no arquivo `LICENSE`.

- **Pode** copiar, redistribuir e adaptar, inclusive para usar em outros projetos.
- **Precisa** citar a origem: dar crédito a Tabajara Labs, incluir o link deste repositório (https://github.com/TabajaraLabs/Apple-IIe-Altera-DE1), indicar se fez alterações e manter o aviso da licença. Sugestão: *"Baseado em Apple-IIe-Altera-DE1, de Tabajara Labs (https://github.com/TabajaraLabs/Apple-IIe-Altera-DE1), CC BY‑NC 4.0."*
- **Não pode** usar para fins comerciais (vender, incluir em produto ou serviço pago etc.). Para uso comercial, fale com o autor.

## 2. Projeto da FPGA: GPL v3

Vale para `src/`, `gravador/src/`, `quartus/` e `gravador/quartus/`: **GNU General Public License, versão 3 ou posterior**. O texto está em `src/LICENSE`.

O motivo: o projeto parte do núcleo [apple2efpga](https://github.com/gyurco/apple2efpga) e usa módulos sob GPL. A GPL exige que o conjunto continue sob ela e não permite acrescentar restrições, como a de uso não comercial.

Alguns arquivos dessas pastas têm licença própria, mais permissiva, escrita no cabeçalho (por exemplo o T80, o YM2149 e o modelo do SSI263, este sob MIT).

## O que não está aqui

As ROMs e os discos não fazem parte do repositório e pertencem aos seus titulares. Veja `roms/LEIA-ME.md`.

## Aviso da licença MIT (modelo do SSI263)

`src/ssi263_tab.vhd`, `src/ssi263x2.vhd` e as cópias em `gravador/src/` derivam do projeto ssi263-speech:

> Copyright (c) 2026 Tamas Geczy
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

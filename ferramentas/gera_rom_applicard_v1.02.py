#!/usr/bin/env python3
# Gera src/appli_rom.vhd a partir da ROM original da PCPI (2 KB), sem os testes
# de partida a frio (as M4K acabaram e a ROM inteira gastaria muita logica).
# Ficam iguais: vetores, identificacao, inicio, laco de comandos ($026C-$03EE).
# uso (na raiz do projeto): python3 ferramentas/gera_rom_applicard_v1.02.py
o=bytearray(open('roms/pcpi_original_v1.01.bin','rb').read())
n=bytearray(b'\0'*1024)
for a,b in ((0x00,0x58),(0x66,0x77),(0xB0,0xD3),(0x26C,0x3EF)): n[a:b]=o[a:b]
assert n[0xCC:0xCF]==b'\xC2\xD3\x00'
n[0xCC:0xCF]=b'\xC2\xCF\x00'          # partida a frio: pula os testes
assert n[0x28B:0x28E]==b'\xC3\xEF\x03'
n[0x28B:0x28E]=b'\xC3\x76\x02'        # sem o teste de memoria sem fim apos 2 minutos
usado=[any(a<=i<b for a,b in ((0,0x58),(0x66,0x77),(0xB0,0xD3),(0x26C,0x3EF))) for i in range(1024)]
L=["-- GERADO por ferramentas/gera_rom_applicard_v1.02.py: nao editar.",
"-- ROM de boot da Appli-Card (c) 1982 Personal Computer Products, Inc., reduzida.",
"library ieee;\nuse ieee.std_logic_1164.all;\nuse ieee.numeric_std.all;\n",
"entity appli_rom is\n  port (a : in std_logic_vector(10 downto 0); q : out std_logic_vector(7 downto 0));\nend entity;\n",
"architecture rtl of appli_rom is\nbegin\n  process (a)\n  begin\n    case to_integer(unsigned(a)) is"]
for i in range(1024):
    if usado[i] and n[i]!=0: L.append('      when %d => q <= x"%02X";'%(i,n[i]))
L+=['      when others => q <= x"00";','    end case;\n  end process;\nend architecture;']
open('src/appli_rom.vhd','w').write('\n'.join(L)+'\n')
print(sum(usado),'bytes usados')

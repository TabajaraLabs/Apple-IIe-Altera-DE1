#!/usr/bin/env python3
# Gera src/menu_font.vhd: os 64 primeiros caracteres da fonte do Apple IIe,
# usados pela janela de escolha de discos, a partir de roms/video.mif.
# uso (na raiz do projeto): python3 ferramentas/gera_menu_font_v1.01.py
import re
d={}
for l in open('roms/video.mif').read().split('BEGIN')[1].split(';'):
    m=re.match(r'\s*([0-9A-Fa-f]+)\s*:\s*([0-9A-Fa-f\s]+)',l)
    if m:
        for i,v in enumerate(m[2].split()): d[int(m[1],16)+i]=int(v,16)
h=['-- gerado de roms/video.mif: os 64 primeiros caracteres da fonte do Apple IIe','library ieee;','use ieee.std_logic_1164.all;','use ieee.numeric_std.all;','',
'entity menu_font is','  port (clk : in std_logic; a : in unsigned(8 downto 0); q : out std_logic_vector(7 downto 0));','end entity;','',
'architecture rtl of menu_font is','  type rom_t is array (0 to 511) of std_logic_vector(7 downto 0);','  constant rom : rom_t := (']
for i in range(0,512,8):
    h.append('    '+', '.join('x"%02X"'%d[k] for k in range(i,i+8))+(',' if i<504 else ''))
h+=['  );','begin','  process (clk)','  begin','    if rising_edge(clk) then q <= rom(to_integer(a)); end if;','  end process;','end architecture;']
open('src/menu_font.vhd','w').write('\n'.join(h)+'\n')

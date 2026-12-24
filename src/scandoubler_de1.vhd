-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- Duplicador de linhas 15,7 kHz -> 31,4 kHz para o VGA da DE1
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity scandoubler_de1 is
  port (
    clk_14m, clk_28m : in  std_logic;
    hs_in            : in  std_logic;                      -- ativo em 0
    rgb_in           : in  std_logic_vector(11 downto 0);
    hs_out           : out std_logic;
    rgb_out          : out std_logic_vector(11 downto 0));
end entity;

architecture rtl of scandoubler_de1 is
  -- O Apple gera 15,7 mil linhas por segundo e o monitor VGA precisa do dobro.
  -- Enquanto uma linha e gravada a 14 MHz, a anterior e lida duas vezes a 28 MHz.
  -- O sincronismo horizontal vai junto na memoria, entao sai dobrado sozinho.
  -- duas linhas de ate 1024 pontos: {HS, R, G, B}
  type ram_t is array (0 to 2047) of std_logic_vector(12 downto 0);
  signal ram : ram_t;
  signal wcnt, rcnt : unsigned(9 downto 0) := (others => '0');
  signal page : std_logic := '0';
  signal hs_d : std_logic := '1';
  signal q : std_logic_vector(12 downto 0);
begin
  grava : process (clk_14m)
  begin
    if rising_edge(clk_14m) then
      hs_d <= hs_in;
      -- Comeco de linha: troca a pagina de gravacao.
      if hs_d = '1' and hs_in = '0' then
        wcnt <= (others => '0');
        page <= not page;
      else
        wcnt <= wcnt + 1;
      end if;
      ram(to_integer(page & wcnt)) <= hs_in & rgb_in;
    end if;
  end process;

  le : process (clk_28m)
    variable page_d : std_logic;
  begin
    if rising_edge(clk_28m) then
      -- cada linha NTSC tem 912 ciclos de 14M: le duas vezes a 28M
      if page /= page_d or rcnt = 911 then
        rcnt <= (others => '0');
      else
        rcnt <= rcnt + 1;
      end if;
      page_d := page;
      q <= ram(to_integer((not page) & rcnt));
    end if;
  end process;

  hs_out  <= q(12);
  rgb_out <= q(11 downto 0);
end architecture;

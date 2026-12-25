-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- Mistura do alto-falante, da Mockingboard e da fala, em estereo - DE1 v1.19
-- Faz a media de 128 amostras por periodo do codec (tira o chiado de
-- aliasing), remove o nivel continuo e limita em 16 bits.
-- Niveis (v1.19): um canal do AY no volume maximo soa como o alto-falante.  Os tres
-- canais juntos passariam do fim da escala; por isso, acima de 3/4 dela o som cresce
-- 8 vezes mais devagar (joelho), em vez de ser cortado.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity audio_mix is
  port (
    clk : in std_logic;
    frame : in std_logic;                       -- uma vez a cada 384 ciclos
    vol : in std_logic_vector(1 downto 0);      -- 00 max, 01 -12 dB, 10 -24 dB, 11 mudo
    speaker : in std_logic;
    k7 : in std_logic := '0';                   -- saida de cassete
    psg_l, psg_r : in unsigned(9 downto 0);
    fala_l, fala_r : in signed(15 downto 0);
    out_l, out_r : out unsigned(15 downto 0));
end entity;

architecture rtl of audio_mix is
  type s_t is array (0 to 1) of signed(31 downto 0);
  type u_t is array (0 to 1) of unsigned(25 downto 0);
  type p_t is array (0 to 1) of unsigned(9 downto 0);
  type f_t is array (0 to 1) of signed(15 downto 0);
  type o_t is array (0 to 1) of signed(15 downto 0);
  -- soma: acumulador da media.  dc: nivel continuo, seguido por um filtro lento.
  signal soma : u_t := (others => (others => '0'));
  signal dc : s_t := (others => to_signed(131072 * 2048, 32));  -- 19 bits + 11 de fracao
  signal o : o_t := (others => (others => '0'));
  signal p : p_t;
  signal fa : f_t;
  signal tres : unsigned(1 downto 0) := "00";
  signal n : unsigned(7 downto 0) := (others => '0');
begin
  p(0) <= psg_l;
  p(1) <= psg_r;
  fa(0) <= fala_l;
  fa(1) <= fala_r;
  process (clk)
    constant JOELHO : integer := 24576;
    variable x : unsigned(18 downto 0);
    variable y, d, j : signed(19 downto 0);
    variable nivel : unsigned(18 downto 0);
  begin
    if rising_edge(clk) then
      if tres = 2 then tres <= "00"; else tres <= tres + 1; end if;
      for i in 0 to 1 loop
        if frame = '1' then
          x := soma(i)(25 downto 7);                 -- media
          d := signed('0' & x) - resize(dc(i)(31 downto 11), 20);
          dc(i) <= dc(i) + d;                        -- passa-alta de ~3 Hz
          j := d;
          if d > JOELHO then j := JOELHO + shift_right(d - JOELHO, 3);
          elsif d < -JOELHO then j := shift_right(d + JOELHO, 3) - JOELHO;
          end if;
          case vol is
            when "00" => y := j;
            when "01" => y := shift_right(j, 2);
            when "10" => y := shift_right(j, 4);
            when others => y := (others => '0');
          end case;
          if y > 32767 then o(i) <= to_signed(32767, 16);
          elsif y < -32767 then o(i) <= to_signed(-32767, 16);
          else o(i) <= y(15 downto 0);
          end if;
          soma(i) <= (others => '0');
          n <= (others => '0');
          tres <= "00";
        -- Uma amostra a cada 3 relogios, 128 por periodo do codec.
        elsif tres = 2 and n(7) = '0' then
          -- fala x 2, deslocada de 131072 para a conta ficar positiva; AY x 256
          nivel := unsigned(resize(fa(i) & "0", 19) + to_signed(131072, 19)) + (p(i) & "00000000");
          -- alto-falante 49152 (vai ate o joelho, sem saturar), cassete 24576
          if speaker = '1' then nivel := nivel + 49152; end if;
          if k7 = '1' then nivel := nivel + 24576; end if;
          soma(i) <= soma(i) + nivel;
          n <= n + 1;
        end if;
      end loop;
    end if;
  end process;
  out_l <= unsigned(o(0));
  out_r <= unsigned(o(1));
end architecture;

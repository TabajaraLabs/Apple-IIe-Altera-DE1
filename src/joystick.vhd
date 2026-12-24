-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- joystick - entrada de jogos do Apple IIe com um 558 na placa de expansao - DE1 v1.17
-- pdl_i: saidas do 558 (1 enquanto conta).  Sem a placa (ou sem o potenciometro) o pino
-- fica sempre em 1: ai o eixo vale o centro e os botoes da placa sao ignorados.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity joystick is
  port (
    clk, clk_2m, strobe : in std_logic;
    pdl_i : in std_logic_vector(3 downto 0);
    pb_i : in std_logic_vector(2 downto 0);
    pdl : out std_logic_vector(3 downto 0);
    pb : out std_logic_vector(2 downto 0);
    gatilho_n : out std_logic);
end entity;

architecture rtl of joystick is
  -- visto: a saida do 558 desceu nesta janela de 18 ms.  vivo: desceu na anterior,
  -- ou seja, ha um 558 com potenciometro nesse eixo.
  signal s0, s1, visto, vivo : std_logic_vector(3 downto 0) := "0000";
  signal b0, b1 : std_logic_vector(2 downto 0) := "000";
  signal jan : unsigned(17 downto 0) := (others => '0');      -- 18 ms
  signal c : natural range 0 to 2800 := 0;                    -- centro: 1,4 ms
  signal d2m, meio : std_logic := '0';
begin
  process (clk) begin
    if rising_edge(clk) then
      s0 <= pdl_i; s1 <= s0;
      b0 <= pb_i; b1 <= b0;
      -- O 558 dispara na descida, quando o programa le $C070.
      gatilho_n <= not strobe;
      jan <= jan + 1;
      visto <= visto or not s1;
      if jan = 0 then vivo <= visto; visto <= "0000"; end if;
      d2m <= clk_2m;
      -- Eixo de mentira para quando nao ha joystick: para no centro.
      if d2m = '0' and clk_2m = '1' then
        if strobe = '1' then c <= 2800; elsif c /= 0 then c <= c - 1; end if;
      end if;
      if c /= 0 then meio <= '1'; else meio <= '0'; end if;
      for i in 0 to 3 loop
        if vivo(i) = '1' then pdl(i) <= s1(i); else pdl(i) <= meio; end if;
      end loop;
      if vivo /= "0000" then pb <= b1; else pb <= "000"; end if;
    end if;
  end process;
end architecture;

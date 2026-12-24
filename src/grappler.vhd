-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- grappler - Pro Grappler para o slot 2 - DE1 v1.17
-- Mapa levantado no projeto UltraGrappler (UltraGrappler_CPLD_ATmega32_v1.12):
--   $C0A0  W: dado para a impressora   R: 0, chaves 3..1, BUSY, PE, SELECT, ACK
--   $C0A1  W: banco (0 a 14 ROM, 15 RAM)     $C0A3  R: chaves 6..4
--   Escrita em $C800-$CFFF vai sempre para a RAM de 2 KB; leitura so no banco 15.
-- Chaves todas em OFF (modo transparente).
-- So desta versao, para teste: $C0AF W bit 0 = finge uma impressora pronta;
--   $C0AE R ultimo byte, $C0AF R quantos bytes sairam.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity grappler is
  port (
    clk, reset, phase_f : in std_logic;
    a : in unsigned(10 downto 0);
    din : in unsigned(7 downto 0);
    we, dev_sel, c8_sel : in std_logic;            -- c8_sel: $C800-$CFFF deste slot
    rom_q : in unsigned(7 downto 0);
    dout : out unsigned(7 downto 0);
    banco : out unsigned(3 downto 0);
    p_d : out std_logic_vector(7 downto 0);
    p_stb_n : out std_logic;
    p_ack_n, p_busy, p_pe, p_sel : in std_logic);
end entity;

architecture rtl of grappler is
  -- bk: banco da ROM.  t: conta o pulso de STROBE.  conta: bytes enviados (teste).
  signal bk : unsigned(3 downto 0) := x"0";
  signal dado, conta : unsigned(7 downto 0) := x"00";
  signal ack, teste : std_logic := '1';
  signal s_ack, s_busy : std_logic_vector(1 downto 0) := "11";
  signal s_pe, s_sel : std_logic_vector(1 downto 0) := "00";
  signal t : natural range 0 to 3 := 0;
  signal ram_we : std_logic;
  signal ram_q : std_logic_vector(7 downto 0);
  signal st : unsigned(3 downto 0);
begin
  banco <= bk;
  p_d <= std_logic_vector(dado);
  -- Estado que a ROM espera para mandar o proximo byte: ACK e SELECT em 1, PE e BUSY em 0.
  st <= "0011" when teste = '1' and t = 0 else "1010" when teste = '1'
        else s_busy(1) & s_pe(1) & s_sel(1) & ack;
  -- A RAM fica por baixo da ROM: a gravacao sempre entra nela.  O firmware usa isso
  -- para copiar rotinas da ROM para a RAM no mesmo endereco.
  ram_we <= c8_sel and we and phase_f;
  ram : entity work.spram generic map (11, 8, "")
    port map (address => std_logic_vector(a), clock => clk, data => std_logic_vector(din), wren => ram_we, q => ram_q);

  dout <= "0111" & st when dev_sel = '1' and a(3 downto 0) = 0 else
          x"07" when dev_sel = '1' and a(3 downto 0) = 3 else
          dado when dev_sel = '1' and a(3 downto 0) = 14 else
          conta when dev_sel = '1' and a(3 downto 0) = 15 else
          x"FF" when dev_sel = '1' else
          unsigned(ram_q) when c8_sel = '1' and bk = 15 else rom_q;

  process (clk) begin
    if rising_edge(clk) then
      s_ack <= s_ack(0) & p_ack_n;
      s_busy <= s_busy(0) & p_busy;
      s_pe <= s_pe(0) & p_pe;
      s_sel <= s_sel(0) & p_sel;
      -- O ACK da impressora e um pulso curto; fica guardado ate o proximo byte.
      if s_ack(1) = '0' then ack <= '1'; end if;
      if phase_f = '1' then
        -- 1 us com o dado parado, 1 us de STROBE, 1 us de folga
        p_stb_n <= '1';
        if t = 3 then p_stb_n <= teste; end if;
        if t /= 0 then t <= t - 1; end if;
        if dev_sel = '1' and we = '1' then
          case to_integer(a(3 downto 0)) is
            when 0 => dado <= din; ack <= '0'; t <= 3; conta <= conta + 1;
            when 1 => bk <= din(3 downto 0);
            when 15 => teste <= din(0); conta <= x"00";
            when others => null;
          end case;
        end if;
      end if;
      if reset = '1' then bk <= x"0"; ack <= '1'; t <= 0; teste <= '0'; p_stb_n <= '1'; end if;
    end if;
  end process;
end architecture;

-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- sd_spi - SPI simples para o cartao SD, no slot 7 ($C0F0) - v1.13
-- start = '1': inicia a troca enviando $FF (leitura sequencial, $C0F2)
--   $C0F0  W: envia um byte (inicia a troca)   R: byte recebido
--   $C0F1  R: bit 7 = ocupado
--          W: bit 0 = seleciona o cartao (DAT3 em 0), bit 1 = rapido (7 MHz)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sd_spi is
  port (
    clk  : in std_logic;                       -- 14,286 MHz
    reset : in std_logic := '0';               -- solta o cartao
    wr   : in std_logic;                       -- pulso de 1 ciclo
    start : in std_logic;
    a0   : in std_logic;
    -- emprestado ao disquete (slot 6): ele manda no CS e nos dados, sempre rapido
    dono, d_cs, d_go : in std_logic := '0';
    d_tx : in unsigned(7 downto 0) := x"FF";
    ocup, livre : out std_logic;
    rx_q : out unsigned(7 downto 0);
    din  : in unsigned(7 downto 0);
    dout : out unsigned(7 downto 0);
    sd_clk, sd_mosi, sd_cs_n : out std_logic;
    sd_miso : in std_logic);
end entity;

architecture rtl of sd_spi is
  -- cnt divide o relogio: 397 kHz na partida do cartao, 7,1 MHz no modo rapido.
  signal tx, rx : unsigned(7 downto 0) := x"FF";
  signal cnt : natural range 0 to 31 := 0;
  signal bits : natural range 0 to 8 := 0;
  signal sck, fast, cs : std_logic := '0';
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if wr = '1' and a0 = '1' then
        cs <= din(0); fast <= din(1);
      end if;
      if reset = '1' then cs <= '0'; end if;
      if bits = 0 then
        sck <= '0';
        if (wr = '1' and a0 = '0') or start = '1' or d_go = '1' then
          if d_go = '1' then tx <= d_tx; elsif start = '1' then tx <= x"FF"; else tx <= din; end if;
          bits <= 8;
          if fast = '1' or dono = '1' then cnt <= 0; else cnt <= 17; end if;
        end if;
      elsif cnt /= 0 then
        cnt <= cnt - 1;
      else
        if fast = '1' or dono = '1' then cnt <= 0; else cnt <= 17; end if;
        if sck = '0' then                      -- subida: amostra MISO
          sck <= '1';
          rx <= rx(6 downto 0) & sd_miso;
        else                                   -- descida: proximo bit
          sck <= '0';
          tx <= tx(6 downto 0) & '1';
          bits <= bits - 1;
        end if;
      end if;
    end if;
  end process;

  sd_clk  <= sck;
  -- Parado, MOSI fica em 1 (o cartao exige isso entre comandos).
  sd_mosi <= tx(7) when bits /= 0 else '1';
  sd_cs_n <= not d_cs when dono = '1' else not cs;
  ocup <= '1' when bits /= 0 else '0';
  -- O disquete so toma o cartao emprestado se o slot 7 nao estiver no meio de nada.
  livre <= '1' when bits = 0 and cs = '0' else '0';
  rx_q <= rx;
  dout <= rx when a0 = '0' else x"80" when bits /= 0 else x"00";
end architecture;

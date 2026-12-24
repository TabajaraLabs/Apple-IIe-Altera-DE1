-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- flash_port - registradores da flash no slot 7 - v1.13
--   $C0F8/F9/FA W: endereco (22 bits; escrever em $C0FA ja busca o dado)
--   $C0FB R: dado e avanca    W: grava no chip, sem avancar
--   $C0FC R: dado e busca de novo o mesmo endereco (para esperar a gravacao)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity flash_port is
  port (
    clk, phase_f, dev_sel, cpu_we : in std_logic;
    a : in unsigned(3 downto 0);
    din : in unsigned(7 downto 0);
    dout : out unsigned(7 downto 0);
    req, we : out std_logic;
    fa : out unsigned(21 downto 0);
    fd : out unsigned(7 downto 0);
    fq : in unsigned(7 downto 0);
    ack : in std_logic);
end entity;

architecture rtl of flash_port is
  signal ad : unsigned(21 downto 0) := (others => '0');
  signal wd, rd : unsigned(7 downto 0) := x"00";
  signal w, r : std_logic := '0';
begin
  fa <= ad; fd <= wd; we <= w; req <= r; dout <= rd;
  process (clk) begin
    if rising_edge(clk) then
      r <= '0';
      -- A flash atendeu: se era leitura, guarda o dado para o proximo acesso do Apple.
      if ack = '1' then
        w <= '0';
        if w = '0' then rd <= fq; end if;
      end if;
      -- Tudo vale no fim do ciclo do Apple, quando endereco e dado estao firmes.
      if phase_f = '1' and dev_sel = '1' then
        if cpu_we = '1' then
          case a is
            when x"8" => ad(7 downto 0) <= din;
            when x"9" => ad(15 downto 8) <= din;
            when x"A" => ad(21 downto 16) <= din(5 downto 0); r <= '1'; w <= '0';
            when x"B" => wd <= din; w <= '1'; r <= '1';
            when others => null;
          end case;
        elsif a = x"B" then ad <= ad + 1; r <= '1'; w <= '0';
        elsif a = x"C" then r <= '1'; w <= '0';
        end if;
      end if;
    end if;
  end process;
end architecture;

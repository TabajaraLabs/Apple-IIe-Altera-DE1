-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- esp_uart - liga um ESP-01 (ESP8266 de 8 pinos) a Uthernet II por TX e RX - v1.18
-- O ESP-01 nao tem pinos para o SPI, mas a serial dele chega a varios Mbps.  Aqui
-- ela trabalha a 14,2857 MHz / 5 = 2,857 Mbps, que o ESP gera sem erro (80 MHz / 28).
-- Cada pacote vira uma transacao no barramento SPI interno do uthernet.vhd:
--   ESP manda:  5A A5  n  02  endereco alto  baixo  n dados       (grava)
--               5A A5  n  03  endereco alto  baixo                (le)
--   a FPGA so fala para responder a leitura, com n dados.  n = 0 vale 256.
-- O bootloader do ESP escreve texto a 74880 bps ao ligar.  Isso nao atrapalha: os
-- bytes saem sem bit de parada, e qualquer coisa fora do formato volta ao comeco.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity esp_uart is
  generic (DIV : natural := 5;                    -- relogios por bit da serial
           TBITS : natural := 18);                -- pacote cortado: desiste em 18 ms
  port (
    clk, rstn : in std_logic;                     -- 14,2857 MHz
    rxd : in std_logic;                           -- TX do ESP
    txd : out std_logic;                          -- RX do ESP
    sck, cs_n, mosi : out std_logic;              -- para o uthernet.vhd
    miso : in std_logic);
end entity;

architecture rtl of esp_uart is
  -- serial
  signal rs : std_logic_vector(2 downto 0) := "111";
  signal rc, tc : natural range 0 to DIV + DIV / 2 := 0;
  signal rb : natural range 0 to 9 := 0;
  signal tb : natural range 0 to 10 := 0;
  signal rsh, rq : unsigned(7 downto 0) := x"00";
  signal rok, rruim, tgo : std_logic := '0';
  signal tsh : unsigned(9 downto 0) := (others => '1');
  -- SPI interno: 5 relogios por bit, 40 por byte (a serial leva 50)
  signal sc : natural range 0 to 4 := 0;
  signal sb : natural range 0 to 8 := 0;
  signal sgo, sfim : std_logic := '0';
  signal sd, sh, sr : unsigned(7 downto 0) := x"00";
  -- pacote
  --   M1 M2 TAM CMD EALTO EBAIXO  cabecalho       GRAVA  dados que chegam do ESP
  --   VAZIO  byte de espera da leitura             LE     dados que voltam para ele
  --   FECHA  solta o CS alguns relogios depois do ultimo byte
  type st_t is (M1, M2, TAM, CMD, EALTO, EBAIXO, GRAVA, VAZIO, LE, FECHA);
  signal st : st_t := M1;
  signal n : unsigned(8 downto 0) := (others => '0');
  signal leitura, cs, sck_i, cheio : std_logic := '0';
  signal f : natural range 0 to 7 := 0;
  signal t : unsigned(TBITS - 1 downto 0) := (others => '0');
begin
  txd <= tsh(0);
  cs_n <= not cs;
  sck <= sck_i;
  mosi <= sh(7);

  serial : process (clk)
  begin
    if rising_edge(clk) then
      -- recepcao: amostra no meio de cada bit
      rs <= rs(1 downto 0) & rxd;
      rok <= '0';
      rruim <= '0';
      if rb = 0 then
        if rs(2) = '1' and rs(1) = '0' then rb <= 1; rc <= DIV + DIV / 2 - 1; end if;
      elsif rc /= 0 then rc <= rc - 1;
      else
        rc <= DIV - 1;
        if rb = 9 then
          rb <= 0;
          rq <= rsh;
          rok <= rs(1);                           -- sem bit de parada, o byte nao vale
          rruim <= not rs(1);
        else
          rsh <= rs(1) & rsh(7 downto 1);
          rb <= rb + 1;
        end if;
      end if;
      -- transmissao
      if tb = 0 then
        if tgo = '1' then tsh <= '1' & sr & '0'; tb <= 10; tc <= DIV - 1; end if;
      elsif tc /= 0 then tc <= tc - 1;
      else
        tc <= DIV - 1;
        tsh <= '1' & tsh(9 downto 1);
        tb <= tb - 1;
      end if;
      if rstn = '0' then rb <= 0; tb <= 0; tsh <= (others => '1'); end if;
    end if;
  end process;

  -- troca um byte no SPI interno (modo 0): 2 relogios em baixo, 3 em alto
  spi : process (clk)
  begin
    if rising_edge(clk) then
      sfim <= '0';
      if sb = 0 then
        sck_i <= '0';
        if sgo = '1' then sh <= sd; sb <= 8; sc <= 0; end if;
      elsif sc = 1 then sck_i <= '1'; sr <= sr(6 downto 0) & miso; sc <= 2;
      elsif sc = 4 then
        sck_i <= '0'; sh <= sh(6 downto 0) & '0'; sc <= 0; sb <= sb - 1;
        if sb = 1 then sfim <= '1'; end if;
      else sc <= sc + 1;
      end if;
    end if;
  end process;

  -- Cada byte do cabecalho e dos dados sai no SPI assim que chega; como o SPI e
  -- mais rapido que a serial, nunca ha dois bytes esperando.
  pacote : process (clk)
  begin
    if rising_edge(clk) then
      sgo <= '0';
      tgo <= '0';
      t <= t + 1;
      if rok = '1' or st = M1 or st = LE or st = VAZIO then t <= (others => '0'); end if;
      case st is
        when M1 =>
          cs <= '0';
          if rok = '1' and rq = x"5A" then st <= M2; end if;
        when M2 =>
          if rok = '1' then
            if rq = x"A5" then st <= TAM; elsif rq /= x"5A" then st <= M1; end if;
          end if;
        when TAM =>
          if rok = '1' then
            n <= '0' & rq;
            if rq = 0 then n <= "100000000"; end if;
            st <= CMD;
          end if;
        when CMD =>
          if rok = '1' then
            leitura <= rq(0);
            if rq = x"02" or rq = x"03" then cs <= '1'; sd <= rq; sgo <= '1'; st <= EALTO; else st <= M1; end if;
          end if;
        when EALTO => if rok = '1' then sd <= rq; sgo <= '1'; st <= EBAIXO; end if;
        when EBAIXO =>
          if rok = '1' then
            sd <= rq; sgo <= '1';
            if leitura = '1' then st <= VAZIO; f <= 0; else st <= GRAVA; end if;
          end if;
        when GRAVA =>
          f <= 7;
          if rok = '1' then
            sd <= rq; sgo <= '1';
            n <= n - 1;
            if n = 1 then st <= FECHA; end if;
          end if;
        when VAZIO =>                             -- fim do endereco, byte de espera, 1o dado
          cheio <= '0';
          if sfim = '1' then
            sd <= x"00"; sgo <= '1';
            f <= f + 1;
            if f = 1 then st <= LE; end if;
          end if;
        when LE =>                                -- enquanto um byte sai pela serial, o SPI busca outro
          if sfim = '1' then cheio <= '1'; end if;
          f <= 7;
          if cheio = '1' and tb = 0 and tgo = '0' then
            tgo <= '1'; cheio <= '0';
            n <= n - 1;
            if n = 1 then st <= FECHA; else sgo <= '1'; end if;
          end if;
        when FECHA =>
          if sb = 0 and sgo = '0' then
            if f = 0 then cs <= '0'; st <= M1; else f <= f - 1; end if;
          end if;
      end case;
      -- byte estragado ou pacote cortado: volta ao comeco
      if rruim = '1' or t = (t'range => '1') or rstn = '0' then st <= M1; cs <= '0'; end if;
    end if;
  end process;
end architecture;

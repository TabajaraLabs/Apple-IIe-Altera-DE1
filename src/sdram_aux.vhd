-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- sdram_aux - memoria auxiliar extra (RamWorks III) na SDRAM de 8 MB - v1.16
-- Trabalha a 14,3 MHz. O relogio da SDRAM vem de uma saida propria do PLL,
-- adiantada 3 ns (como no Minimig-DE1 e nos exemplos da DE1).
--   PHI0 sobe:  ACTIVATE            +1: READ/WRITE com auto-precharge
--   +4: captura do dado lido (CAS 2) PHI0 desce: AUTO REFRESH e, 70 ns depois,
--   um acesso da porta B (Uthernet: 32 KB no banco 0, que a RamWorks nao usa)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sdram_aux is
  port (
    clk : in std_logic;                        -- 14,286 MHz
    clk_ram : in std_logic;                    -- o mesmo, adiantado 3 ns (PLL)
    rstn : in std_logic;                       -- PLL travado
    phase_r, phase_f : in std_logic;           -- PHI0 vai subir / vai descer
    req, we : in std_logic;                    -- acesso do processador
    addr : in unsigned(22 downto 0);           -- banco(7) & endereco(16)
    din : in unsigned(7 downto 0);
    dout : out unsigned(7 downto 0);
    b_req, b_we : in std_logic := '0';          -- porta B: pulso; o pedido fica guardado
    b_a : in unsigned(14 downto 0) := (others => '0');
    b_d : in unsigned(7 downto 0) := x"00";
    b_q : out unsigned(7 downto 0);
    b_ack : out std_logic;
    dram_addr : out std_logic_vector(11 downto 0);
    dram_ba : out std_logic_vector(1 downto 0);
    dram_cs_n, dram_ras_n, dram_cas_n, dram_we_n : out std_logic;
    dram_cke, dram_clk, dram_ldqm, dram_udqm : out std_logic;
    dram_dq : inout std_logic_vector(15 downto 0));
end entity;

architecture rtl of sdram_aux is
  -- Comandos da SDRAM nos pinos CS, RAS, CAS e WE.
  subtype cmd_t is std_logic_vector(3 downto 0);      -- CS RAS CAS WE
  constant NOP : cmd_t := "0111";
  constant ACT : cmd_t := "0011";
  constant RD  : cmd_t := "0101";
  constant WR  : cmd_t := "0100";
  constant PRE : cmd_t := "0010";
  constant REF : cmd_t := "0001";
  constant LMR : cmd_t := "0000";

  signal cmd : cmd_t := NOP;
  signal pronto : std_logic := '0';
  signal cont : unsigned(12 downto 0) := (others => '0');
  signal passo : integer range 0 to 4 := 0;
  signal ender : unsigned(22 downto 0) := (others => '0');
  signal escr : std_logic := '0';
  -- Porta B: bp = pedido guardado, bw = e escrita, b = o acesso em curso e dela.
  signal bp, bw, b, pf : std_logic := '0';
  signal ba : unsigned(14 downto 0) := (others => '0');
  signal bd, dado : unsigned(7 downto 0) := x"00";
  signal dq_o : std_logic_vector(15 downto 0) := (others => '0');
  signal dq_oe : std_logic := '0';
begin
  dado <= bd when b = '1' else din;
  dram_clk <= clk_ram;
  dram_cke <= '1';
  dram_cs_n <= cmd(3);
  dram_ras_n <= cmd(2);
  dram_cas_n <= cmd(1);
  dram_we_n <= cmd(0);
  dram_dq <= dq_o when dq_oe = '1' else (others => 'Z');

  process (clk)
  begin
    if rising_edge(clk) then
      cmd <= NOP;
      dq_oe <= '0';
      dram_ldqm <= '0';
      dram_udqm <= '0';
      pf <= phase_f;
      b_ack <= '0';
      if b_req = '1' then bp <= '1'; bw <= b_we; ba <= b_a; bd <= b_d; end if;
      if rstn = '0' then
        cont <= (others => '0'); pronto <= '0'; passo <= 0;
      elsif pronto = '0' then
        -- partida: 200 us, precharge de tudo, 8 refresh, registrador de modo
        dram_ldqm <= '1'; dram_udqm <= '1';
        cont <= cont + 1;
        if cont = 3000 then
          cmd <= PRE; dram_addr <= (10 => '1', others => '0');
        elsif cont > 3000 and cont <= 3032 and cont(1 downto 0) = "00" then
          cmd <= REF;
        elsif cont = 3040 then
          cmd <= LMR; dram_ba <= "00";
          dram_addr <= x"020";                  -- CAS 2, rajada de 1
        elsif cont = 3048 then
          pronto <= '1';
        end if;
      else
        case passo is
          when 0 =>
            b <= '0';
            -- Um relogio depois do refresh sobra tempo para um acesso da porta B.
            if pf = '1' and bp = '1' then
              b <= '1';
              bp <= b_req;
              ender <= "00000000" & ba;
              escr <= bw;
              cmd <= ACT;
              dram_ba <= "00";
              dram_addr <= "000000" & std_logic_vector(ba(14 downto 9));
              passo <= 1;
            elsif phase_r = '1' and req = '1' then
              ender <= addr;
              escr <= we;
              cmd <= ACT;
              dram_ba <= std_logic_vector(addr(22 downto 21));
              dram_addr <= std_logic_vector(addr(20 downto 9));
              passo <= 1;
            end if;
          when 1 =>                             -- coluna, com auto-precharge
            dram_addr <= "0100" & std_logic_vector(ender(8 downto 1));
            if escr = '1' then
              cmd <= WR;
              dq_o <= std_logic_vector(dado) & std_logic_vector(dado);
              dq_oe <= '1';
              -- A memoria tem 16 bits: os sinais DQM escolhem qual dos dois bytes gravar.
              dram_ldqm <= ender(0);
              dram_udqm <= not ender(0);
            else
              cmd <= RD;
            end if;
            passo <= 2;
          -- Espera a latencia de leitura (CAS 2).
          when 2 => passo <= 3;
          when 3 => passo <= 4;
          when 4 =>
            if escr = '0' then
              if b = '1' then
                if ender(0) = '0' then b_q <= unsigned(dram_dq(7 downto 0)); else b_q <= unsigned(dram_dq(15 downto 8)); end if;
              elsif ender(0) = '0' then dout <= unsigned(dram_dq(7 downto 0));
              else dout <= unsigned(dram_dq(15 downto 8));
              end if;
            end if;
            b_ack <= b;
            passo <= 0;
        end case;
        if phase_f = '1' then cmd <= REF; end if;   -- um refresh por ciclo
      end if;
    end if;
  end process;
end architecture;

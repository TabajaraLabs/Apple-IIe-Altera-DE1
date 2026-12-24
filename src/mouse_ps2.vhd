-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- mouse_ps2 - mouse PS/2: liga o envio de movimento e entrega cada pacote - DE1 v1.17
-- clk_oe/dat_oe em 1 puxam a linha para 0 (dreno aberto).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mouse_ps2 is
  generic (MS : natural := 14286);                 -- relogios em 1 ms
  port (
    clk, rstn : in std_logic;
    clk_i, dat_i : in std_logic;
    clk_oe, dat_oe : out std_logic;
    novo : out std_logic;                          -- pulso: pacote pronto
    botao : out std_logic;
    dx, dy : out signed(8 downto 0));
end entity;

architecture rtl of mouse_ps2 is
  -- f: filtro do relogio.  So muda de estado com 8 amostras iguais (0,5 us).
  signal f : std_logic_vector(7 downto 0) := (others => '1');
  signal c, cd, d0, d1 : std_logic := '1';
  signal ms_c : natural range 0 to MS - 1 := 0;
  signal tempo : unsigned(9 downto 0) := (others => '0');   -- ms sem borda
  signal n : natural range 0 to 11 := 0;
  signal sh : std_logic_vector(10 downto 0) := (others => '1');
  signal ligado, tk : std_logic := '0';
  -- O mouse nasce calado: e preciso mandar o comando F4 (ligar o envio).
  --   SEGURA  prende o relogio em 0 por 1 ms, pedindo a vez
  --   MANDA   solta o relogio; o mouse da os pulsos e eu ponho os bits
  type st_t is (RECEBE, SEGURA, MANDA, ESPERA_ACK);
  signal st : st_t := RECEBE;
  signal k : natural range 0 to 2 := 0;
  signal b0, b1 : std_logic_vector(7 downto 0) := x"00";
  constant CMD : std_logic_vector(9 downto 0) := "10" & x"F4";   -- parada, paridade impar, F4
  signal dres, dout : std_logic := '1';
begin
  dat_oe <= not dout;
  process (clk)
    variable q : std_logic_vector(7 downto 0);
    variable cai : std_logic;
  begin
    if rising_edge(clk) then
      novo <= '0';
      d0 <= dat_i; d1 <= d0;
      f <= f(6 downto 0) & clk_i;
      if f = x"FF" then c <= '1'; elsif f = x"00" then c <= '0'; end if;
      cd <= c;
      cai := cd and not c;
      tk <= '0';
      if ms_c = MS - 1 then ms_c <= 0; tk <= '1'; else ms_c <= ms_c + 1; end if;
      if cai = '1' then tempo <= (others => '0');
      elsif tk = '1' and tempo /= 1023 then tempo <= tempo + 1;
      end if;

      case st is
        when RECEBE =>
          clk_oe <= '0'; dout <= '1';
          if tempo > 3 then n <= 0; end if;                  -- quadro cortado
          if tempo > 20 then k <= 0; end if;                 -- pacote cortado
          if cai = '1' then
            sh <= d1 & sh(10 downto 1);
            if n = 10 then
              n <= 0;
              -- Quadro completo: partida, 8 bits, paridade e parada.
              q := sh(9 downto 2);                           -- dados (sh ainda sem a parada)
              if sh(1) = '0' then
                if ligado = '0' then
                  if q = x"FA" then ligado <= '1'; k <= 0; end if;
                elsif q = x"AA" and k = 0 then ligado <= '0';  -- mouse religado
                -- Pacote de 3 bytes: botoes e sinais, X, Y.  O bit 3 do primeiro e sempre 1,
                -- o que ajuda a reencontrar o comeco se um byte se perder.
                elsif k = 0 then
                  if q(3) = '1' then b0 <= q; k <= 1; end if;
                elsif k = 1 then b1 <= q; k <= 2;
                else
                  k <= 0; novo <= '1'; botao <= b0(0);
                  dx <= signed(b0(4) & b1); dy <= signed(b0(5) & q);
                  -- Estouro: usa o maior movimento possivel naquele sentido.
                  if b0(6) = '1' then dx <= (others => b0(4)); end if;
                  if b0(7) = '1' then dy <= (others => b0(5)); end if;
                end if;
              end if;
            else n <= n + 1;
            end if;
          end if;
          if ligado = '0' and tempo > 700 then st <= SEGURA; tempo <= (others => '0'); end if;
        when SEGURA =>                                       -- relogio em 0 por 1 ms: vou falar
          clk_oe <= '1';
          if tempo = 1 then dout <= '0'; end if;
          if tempo = 2 then st <= MANDA; clk_oe <= '0'; n <= 0; tempo <= (others => '0'); end if;
        when MANDA =>
          if cai = '1' and tempo < 20 then
            if n < 10 then dout <= CMD(n); n <= n + 1; else dout <= '1'; n <= 0; st <= ESPERA_ACK; end if;
          end if;
          if tempo >= 20 then dout <= '1'; st <= RECEBE; n <= 0; end if;
        when ESPERA_ACK => n <= 0; if c = '1' and d1 = '1' then st <= RECEBE; end if;
          if tempo >= 20 then st <= RECEBE; end if;
      end case;
      if rstn = '0' then st <= RECEBE; ligado <= '0'; n <= 0; k <= 0; clk_oe <= '0'; dout <= '1'; end if;
    end if;
  end process;
end architecture;

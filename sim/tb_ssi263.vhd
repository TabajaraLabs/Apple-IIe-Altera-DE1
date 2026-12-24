-- Compara o ssi263x2 com o modelo em C (seq.txt -> saida.txt)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
entity tb_ssi263 is end;
architecture t of tb_ssi263 is
  signal clk, ce, reset : std_logic := '0';
  signal wr, ar, am : std_logic_vector(0 to 1) := "00";
  signal rs : unsigned(2 downto 0) := "000";
  signal d : unsigned(7 downto 0) := x"00";
  signal s0, s1 : signed(15 downto 0);
  signal n : integer := 0;
  signal fim : boolean := false;
begin
  clk <= not clk after 35 ns when not fim else '0';
  u : entity work.ssi263x2 port map (clk, ce, reset, wr, rs, d, ar, s0, s1, am);
  process begin
    while not fim loop
      for i in 1 to 8 loop wait until rising_edge(clk); end loop;
      ce <= '1'; wait until rising_edge(clk); ce <= '0';
    end loop; wait;
  end process;
  process
    file f : text open read_mode is "seq.txt";
    file g : text open write_mode is "saida.txt";
    variable l, lo : line; variable tk, r : integer; variable v : std_logic_vector(7 downto 0);
    variable lig : boolean := false;
  begin
    while not endfile(f) loop
      readline(f, l); read(l, tk); read(l, r); hread(l, v);
      while n < tk loop
        wait until rising_edge(clk);
        if am(0) = '1' then
          write(lo, to_integer(s0)); write(lo, string'(" ")); write(lo, to_integer(s1)); writeline(g, lo); n <= n + 1; wait for 0 ns;
        end if;
      end loop;
      if r < 8 then
        loop wait until falling_edge(clk); exit when ce = '1'; end loop;
        rs <= to_unsigned(r, 3); d <= unsigned(v); wr <= "11";
        wait until rising_edge(clk); wait for 1 ns; wr <= "00";
      end if;
    end loop;
    fim <= true; wait;
  end process;
end;

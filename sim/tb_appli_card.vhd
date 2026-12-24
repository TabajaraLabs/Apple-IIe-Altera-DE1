-- Teste da Appli-Card: protocolo da ROM, bancos e disputa da SRAM com o Apple
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity tb_appli_card is end;
architecture t of tb_appli_card is
  signal clk, r, f, phi0, reset, we, ds, ocup, dono, esc, wn, alto : std_logic := '0';
  signal a : unsigned(15 downto 0) := x"0300";
  signal d, q : unsigned(7 downto 0) := x"00";
  signal ra : std_logic_vector(17 downto 0);
  signal rdo : std_logic_vector(7 downto 0);
  signal rdi : std_logic_vector(15 downto 0) := x"0000";
  signal fim : boolean := false;
  signal ciclo : integer := 0;
begin
  clk <= not clk after 35 ns when not fim else '0';
  u : entity work.appli_card port map (clk, reset, r, f, phi0, a, d, we, ds, q, ocup, dono, esc, wn, ra, alto, rdo, rdi);
  process begin
    while not fim loop
      for i in 0 to 13 loop
        r <= '0'; f <= '0';
        if i = 6 then r <= '1'; end if;
        if i = 13 then f <= '1'; end if;
        wait until rising_edge(clk);
        if i = 6 then phi0 <= '1'; end if;
        if i = 13 then phi0 <= '0'; ciclo <= ciclo + 1; end if;
        -- a SRAM tem de estar livre nos 2 ultimos relogios de cada meia fase
        if i = 5 or i = 6 or i = 12 or i = 13 then
          assert dono = '0' report "Z80 na vez do Apple, relogio " & integer'image(i) severity failure;
        end if;
        assert not (dono = '1' and phi0 = '1' and ocup = '1') report "Z80 com a SRAM ocupada" severity failure;
      end loop;
    end loop; wait;
  end process;
  process begin   -- 6502 grava em 1 de cada 5 ciclos
    while not fim loop
      for i in 1 to 5 loop wait until rising_edge(clk) and f = '1'; if i = 4 then ocup <= '1' after 5 ns; else ocup <= '0' after 5 ns; end if; end loop;
    end loop; wait;
  end process;
  sram : process (clk, ra, dono, alto, rdo, esc, wn)
    type mem_t is array (0 to 262143) of std_logic_vector(15 downto 0);
    type pm is access mem_t; variable m : pm := null;
  begin
    if m = null then m := new mem_t; end if;
    if falling_edge(clk) and wn = '0' then
      assert dono = '1' and esc = '1' report "WE sem dono" severity failure;
      if alto = '1' then m(to_integer(unsigned(ra)))(15 downto 8) := rdo;
      else m(to_integer(unsigned(ra)))(7 downto 0) := rdo; end if;
    end if;
    if dono = '1' and not is_x(ra) then rdi <= transport m(to_integer(unsigned(ra))) after 15 ns; else rdi <= transport x"DEAD" after 15 ns; end if;
  end process;
  process
    procedure fc is begin loop wait until rising_edge(clk); exit when f = '1'; end loop; end;
    procedure io(w : std_logic; ad, v : integer; variable o : out integer) is begin
      a <= to_unsigned(16#C0D0# + ad, 16); we <= w; d <= to_unsigned(v, 8); ds <= '1';
      fc; if is_x(std_logic_vector(q)) then o := -1; else o := to_integer(q); end if; ds <= '0'; we <= '0'; a <= x"0300"; fc;
    end;
    procedure env(v : integer) is variable s, n : integer := 0; begin
      loop io('0', 2, 0, s); exit when s < 128; n := n + 1; assert n < 5000 report "Z80 nao leu" severity failure; end loop; io('1', 1, v, s);
    end;
    procedure rec(variable v : out integer) is variable s, n : integer := 0; begin
      loop io('0', 3, 0, s); exit when s >= 128; n := n + 1; assert n < 5000 report "Z80 nao respondeu" severity failure; end loop; io('0', 0, 0, v);
    end;
    procedure cmd(c, p1, p2 : integer) is begin
      env(c); env(p1 mod 256); env(p1 / 256); if p2 >= 0 then env(p2 mod 256); env(p2 / 256); end if;
    end;
    variable v, t0 : integer;
    type bv is array (natural range <>) of integer;
    -- soma 1..100 na pilha/memoria e manda "OK"; depois conta voltas
    constant P : bv := (16#0E#,79,16#CD#,16#E5#,3, 16#0E#,75,16#CD#,16#E5#,3, 16#C9#);
    -- LD HL,9000h; LD DE,A000h; LD BC,0200h; LDIR; LD C,2Ah; CALL 03E5; RET
    constant L : bv := (16#21#,0,16#90#, 16#11#,0,16#A0#, 1,0,2, 16#ED#,16#B0#, 16#0E#,42, 16#CD#,16#E5#,3, 16#C9#);
  begin
    reset <= '1'; for i in 1 to 5 loop fc; end loop; reset <= '0';
    rec(v); if v = 16#7A# then rec(v); end if;
    report "primeiro byte: " & integer'image(v) & " (90 = Z)"; assert v = 90 severity failure;
    env(0); for i in 1 to 8 loop rec(v); report "id " & integer'image(v); end loop;
    cmd(2, 16#8000#, P'length); for i in P'range loop env(P(i)); end loop;
    env(3); env(0); env(16#80#); rec(v); assert v = 79 severity failure; rec(v); assert v = 75 severity failure;
    report "programa em 8000h rodou";
    for b in 0 to 7 loop                         -- bancos: grava em 8000h
      env(4); env(16#C0#); env(b * 2); cmd(2, 16#8000#, 1); env(100 + b);
    end loop;
    for b in 0 to 7 loop
      env(4); env(16#C0#); env(b * 2); cmd(1, 16#8000#, 1); rec(v);
      report "banco " & integer'image(b) & " = " & integer'image(v);
      if b < 6 then assert v = 100 + b severity failure; else assert v = 255 severity failure; end if;
    end loop;
    env(4); env(16#C0#); env(0);
    cmd(2, 16#9000#, 256); for i in 0 to 255 loop env((i * 7 + 3) mod 256); end loop;
    cmd(2, 16#8100#, L'length); for i in L'range loop env(L(i)); end loop;
    env(3); env(0); env(16#81#); t0 := ciclo; rec(v); assert v = 42 severity failure;
    report "LDIR de 512 bytes: ate " & integer'image(ciclo - t0) & " ciclos do 6502";
    cmd(1, 16#A000#, 256); for i in 0 to 255 loop rec(v); assert v = (i * 7 + 3) mod 256 report "LDIR errado" severity failure; end loop;
    io('0', 5, 0, v); rec(v); if v = 16#7A# then rec(v); end if; assert v = 90 report "reset pelo $C0D5" severity failure;
    report "appli_card: testes passaram"; fim <= true; wait;
  end process;
end;

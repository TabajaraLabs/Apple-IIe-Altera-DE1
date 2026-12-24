library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity tb is end;
architecture t of tb is
  signal clk, pf, we, ds, msel, novo, bot, coe, doe, vbl : std_logic := '0'; signal rst : std_logic := '1'; signal rstn : std_logic := '0';
  signal a : unsigned(3 downto 0) := x"0"; signal din, ds_o, dm_o : unsigned(7 downto 0) := x"00"; signal irq, irqm, tx : std_logic;
  signal mc, md : std_logic := '1'; signal cl, dl : std_logic; signal dx, dy : signed(8 downto 0); signal fim, aceso : boolean := false;
begin
  clk <= not clk after 35 ns when not fim else '0';
  process(clk) variable n : integer := 0; begin if rising_edge(clk) then if n = 13 then n := 0; else n := n+1; end if; if n = 13 then pf <= '1'; else pf <= '0'; end if; end if; end process;
  s : entity work.ssc port map (clk, rst, pf, a, din, we, ds, ds_o, irq, '1', tx, open);
  cl <= mc and not coe; dl <= md and not doe;
  p : entity work.mouse_ps2 generic map (200) port map (clk, rstn, cl, dl, coe, doe, novo, bot, dx, dy);
  m : entity work.mouse_card port map (clk, rst, pf, vbl, a(2 downto 0), din, we, msel, dm_o, irqm, novo, bot, dx, dy);
  -- mouse de mentira
  process
    procedure tecla(b : std_logic_vector(7 downto 0)) is variable p : std_logic := '1'; variable q : std_logic_vector(10 downto 0); begin
      for i in 0 to 7 loop p := p xor b(i); end loop; q := '1' & p & b & '0';
      for i in 0 to 10 loop md <= q(i); wait for 3 us; mc <= '0'; wait for 3 us; mc <= '1'; end loop; md <= '1'; wait for 10 us; end;
    variable r : std_logic_vector(9 downto 0);
  begin
    wait until coe = '1'; wait until coe = '0'; wait for 3 us; assert dl = '0' report "partida" severity failure;
    for i in 0 to 9 loop mc <= '0'; wait for 3 us; mc <= '1'; wait for 2 us; r(i) := dl; wait for 1 us; end loop;
    md <= '0'; wait for 1 us; mc <= '0'; wait for 3 us; mc <= '1'; wait for 1 us; md <= '1'; wait for 20 us;
    assert r = "10" & x"F4" report "comando" severity failure;
    tecla(x"FA");
    wait until aceso;
    tecla("00001001"); tecla(x"14"); tecla(x"05");            -- botao, +20, +5
    wait for 100 us;
    tecla("00101000"); tecla(x"64"); tecla(x"F0");            -- +100, -16
    wait;
  end process;
  process
    procedure poe(r : integer; v : integer; m : boolean := false) is begin a <= to_unsigned(r,4); din <= to_unsigned(v,8); we <= '1'; if m then msel <= '1'; else ds <= '1'; end if;
      wait until rising_edge(clk) and pf='1'; wait for 1 ns; ds <= '0'; msel <= '0'; we <= '0'; wait until rising_edge(clk) and pf='1'; wait for 1 ns; end;
    procedure le(r : integer; v : out integer; m : boolean := false) is begin a <= to_unsigned(r,4); if m then msel <= '1'; else ds <= '1'; end if;
      wait until rising_edge(clk) and pf='1'; if m then v := to_integer(dm_o); else v := to_integer(ds_o); end if; wait for 1 ns; ds <= '0'; msel <= '0'; wait until rising_edge(clk) and pf='1'; wait for 1 ns; end;
    variable x, y : integer; type l is array (natural range <>) of integer;
    constant ct : l := (16#1F#, 16#00#, 16#9F#, 16#3F#); constant cm : l := (16#0B#, 16#0B#, 16#6B#, 16#2B#); variable tt : time;
  begin
    wait for 1 us; rst <= '0'; rstn <= '1'; poe(15, 1);
    for i in ct'range loop
      poe(11, ct(i)); poe(10, cm(i));
      for k in 0 to 7 loop
        poe(8, (k * 37 + 11) mod 256); y := 0;
        if k = 0 then tt := now; end if;
        loop le(9, x); exit when (x / 8) mod 2 = 1; y := y + 1; assert y < 2000 report "sem dado" severity failure; end loop;
        assert x mod 8 = 0 report "erro " & integer'image(x) severity failure;
        le(8, x); if i = 3 then y := (k*37+11) mod 128; else y := (k*37+11) mod 256; end if;
        assert x = y report "ssc " & integer'image(i) & " " & integer'image(x) severity failure;
      end loop;
      report "ssc modo " & integer'image(i) & ": " & time'image((now - tt) / 8) & " por byte";
    end loop;
    poe(10, 9); poe(8, 65); wait until irq = '0' for 2 ms; assert irq = '0' report "irq" severity failure; le(9, x); assert x >= 128 severity failure; wait for 1 us; assert irq = '1' severity failure;
    -- mouse
    poe(15, 7, true); poe(8+4, 7, true);
    poe(8,0,true); poe(9,0,true); poe(10,100,true); poe(11,0,true); poe(15,3,true);      -- X 0..100
    poe(8,10,true); poe(9,0,true); poe(10,200,true); poe(11,0,true); poe(15,4,true);     -- Y 10..200
    aceso <= true;
    wait until irqm = '0'; wait for 1 us; le(8,x,true); assert x = 20 report "x" severity failure; le(9,x,true); assert x = 0 severity failure;
    le(10,x,true); assert x = 10 report "y " & integer'image(x) severity failure; le(12,x,true); assert x = 16#A6# report "estado " & integer'image(x) severity failure;
    le(13,x,true); assert x = 6 severity failure; wait for 1 us; assert irqm = '1' severity failure; poe(15,1,true); le(12,x,true); assert x = 16#C0# severity failure;
    wait until irqm = '0'; wait for 1 us; le(8,x,true); assert x = 100 report "limite" severity failure; le(10,x,true); assert x = 26 report "y2 " & integer'image(x) severity failure;
    report "tudo certo"; fim <= true; wait;
  end process;
end;

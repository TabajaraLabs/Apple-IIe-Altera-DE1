library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use std.textio.all;
entity tb is end;
architecture s of tb is
  constant T : time := 70 ns; constant BIT_T : time := 124*T;
  signal bt : time := 124*T;
  signal clk : std_logic := '0'; signal rstn, rxd : std_logic := '1';
  signal txd, phi0, cpu_we, mc, mwe, mwr, kread, knew, kuse, kpend, dr, dc : std_logic := '0';
  signal ma : std_logic_vector(16 downto 0); signal md : std_logic_vector(7 downto 0);
  signal din : std_logic_vector(15 downto 0); signal kc : std_logic_vector(6 downto 0);
  signal fim : boolean := false;
  type mem_t is array(0 to 131071) of std_logic_vector(7 downto 0);
  signal ph : integer := 0;
begin
  clk <= not clk after T/2 when not fim else '0';
  process(clk) begin if rising_edge(clk) then ph <= (ph+1) mod 14; end if; end process;
  phi0 <= '1' when ph >= 7 else '0';
  cpu_we <= '0';
  process(clk, ma, mc)
    variable m : mem_t := (others => x"00"); variable init : boolean := false;
    variable a : integer;
  begin
    if not init then for i in m'range loop m(i) := std_logic_vector(to_unsigned(i mod 251,8)); end loop; init := true; end if;
    if not is_x(ma) then
      a := to_integer(unsigned(ma(15 downto 0)));
      if mwe = '1' and falling_edge(clk) then m(to_integer(unsigned(ma))) := md; end if;
      din <= m(65536+a) & m(a);
    end if;
  end process;
  u : entity work.dbg_serial generic map (GAP => 20, SW_WAIT => 2000, SW_PROVA => 300000) port map (clk=>clk, rstn=>rstn, rxd=>rxd, txd=>txd,
    phi0=>phi0, cpu_we=>cpu_we, mem_cyc=>mc, mem_we=>mwe, mem_wr=>mwr, mem_addr=>ma, mem_dout=>md, mem_din=>din,
    regs=>x"FA6201FB34051241", sw=>x"0001", key_read=>kread, key_new=>knew, key_code=>kc, key_use=>kuse,
    key_pend=>kpend, do_reset=>dr, do_cold=>dc);
  rxm : process
    variable b : std_logic_vector(7 downto 0); variable l : line;
  begin
    wait until falling_edge(txd); wait for bt*1.5;
    for i in 0 to 7 loop b(i) := txd; wait for bt; end loop;
    if b = x"1B" then write(l, string'("<ESC>")); elsif b = x"01" then write(l, string'("<01>")); elsif b = x"0A" then writeline(output, l); elsif b /= x"0D" then write(l, character'val(to_integer(unsigned(b)))); end if;
  end process;
  keys : process begin
    wait until rising_edge(clk) and kpend = '1';
    wait for 2 us; report "tecla " & integer'image(to_integer(unsigned(kc)));
    kread <= '1'; wait for T; kread <= '0';
  end process;
  stim : process
    procedure tx(s : string) is
      variable b : std_logic_vector(7 downto 0);
    begin
      for k in s'range loop
        b := std_logic_vector(to_unsigned(character'pos(s(k)),8));
        rxd <= '0'; wait for bt*0.99;
        for i in 0 to 7 loop rxd <= b(i); wait for bt*0.99; end loop;
        rxd <= '1'; wait for bt*1.0;
      end loop;
    end;
    procedure cmd(s : string) is begin tx(s & CR & LF); wait for 6 ms; end;
  begin
    wait for 4 ms; cmd("V"); cmd("S"); cmd("M0400"); cmd("W0400:C1C2 C3"); cmd("m400"); cmd("M10400");
    cmd("W10400:55"); cmd("M10400"); cmd("""HI 1"); cmd("K03"); cmd("Z"); cmd("");
    cmd("B6"); bt <= 31*T; wait for 1 ms; cmd("V"); cmd("M0400"); wait for 25 ms; cmd("V");
    cmd("B0"); bt <= 124*T; wait for 1 ms; cmd("V");
    cmd("B5"); bt <= 62*T; wait for 1 ms; cmd("S"); wait for 25 ms;
    bt <= 124*T; wait for 1 ms; cmd("V");
    fim <= true; wait;
  end process;
end;

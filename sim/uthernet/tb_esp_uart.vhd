-- Uthernet II com a SDRAM (modelo) e um ESP-01 ligado pela serial de 2,857 Mbps (esp_uart.vhd)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_esp_uart is end;

architecture t of tb_esp_uart is
  signal clk, clk_ram : std_logic := '0';
  signal rstn, phase_r, phase_f, reset, we, sel : std_logic := '0';
  signal ad : unsigned(3 downto 0) := x"0";
  signal din, dout, mq, bd, bq : unsigned(7 downto 0) := x"00";
  signal ma, bba : unsigned(14 downto 0);
  signal mreq, mwe, breq, bwe, back, pausa, miso, aviso, rwreq, rq, w2 : std_logic;
  signal sck : std_logic := '0'; signal csn : std_logic := '1'; signal mosi : std_logic := '0';
  signal xa : unsigned(22 downto 0);
  signal a : std_logic_vector(11 downto 0);
  signal ba : std_logic_vector(1 downto 0);
  signal cs, ras, cas, wen, cke, dclk, ldqm, udqm : std_logic;
  signal dq : std_logic_vector(15 downto 0) := (others => 'Z');
  signal etx, erx : std_logic := '1';
  signal fim, apple, esp : boolean := false;
begin
  clk <= not clk after 35 ns when not fim else '0';
  clk_ram <= transport clk after 67 ns;
  -- fora dos acessos da Uthernet, a RamWorks usa a porta A em todo ciclo
  rq <= '1'; w2 <= mwe when mreq = '1' else '0';
  xa <= "00000000" & ma when mreq = '1' else to_unsigned(70000, 23);
  u : entity work.sdram_aux port map (clk, clk_ram, rstn, phase_r, phase_f, rq, w2, xa, din, mq,
    breq, bwe, bba, bd, bq, back, a, ba, cs, ras, cas, wen, cke, dclk, ldqm, udqm, dq);
  d : entity work.uthernet port map (clk, rstn, reset, phase_f, ad, din, we, sel, dout, pausa,
    mreq, mwe, ma, mq, breq, bwe, bba, bd, bq, back, sck, csn, mosi, miso, aviso);
  p : entity work.esp_uart generic map (5, 12) port map (clk, rstn, etx, erx, sck, csn, mosi, miso);
  fases : process (clk) variable n : integer := 0; begin
    if rising_edge(clk) then
      if n = 13 then n := 0; else n := n + 1; end if;
      phase_r <= '0'; phase_f <= '0';
      if n = 6 then phase_r <= '1'; end if;
      if n = 13 then phase_f <= '1'; end if;
    end if;
  end process;

  -- modelo da SDRAM (amostra na subida do relogio dela)
  modelo : process (dclk)
    type mem_t is array (0 to 4194303) of std_logic_vector(15 downto 0);
    type pm is access mem_t;
    variable m : pm := null;
    variable row : integer := -1;
    variable bk, w, espera : integer := 0;
    variable leu : std_logic_vector(15 downto 0);
    variable cmd : std_logic_vector(2 downto 0);
    variable modo : boolean := false;
    variable nref : integer := 0;
  begin
    if rising_edge(dclk) then
      if m = null then m := new mem_t; end if;
      if espera > 0 then
        espera := espera - 1;
        if espera = 0 then dq <= leu after 12 ns, (others => 'Z') after 79 ns; end if;
      end if;
      cmd := ras & cas & wen;
      if cs = '0' then
        case cmd is
          when "011" => assert modo report "ACT antes do modo" severity failure;
            row := to_integer(unsigned(a)); bk := to_integer(unsigned(ba));
          when "101" | "100" =>
            assert row >= 0 and a(10) = '1' report "coluna sem linha" severity failure;
            w := (bk * 4096 + row) * 256 + to_integer(unsigned(a(7 downto 0)));
            if cmd = "100" then
              if ldqm = '0' then m(w)(7 downto 0) := dq(7 downto 0); end if;
              if udqm = '0' then m(w)(15 downto 8) := dq(15 downto 8); end if;
            else leu := m(w); espera := 1;
            end if;
            row := -1;
          when "001" => assert row = -1 report "refresh com linha aberta" severity failure; nref := nref + 1;
          when "010" => row := -1;
          when "000" => modo := true; assert a = x"020" and nref >= 8 report "modo" severity failure;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  -- o Apple
  process
    procedure bus1(r : integer; w : std_logic; v : integer) is begin
      wait for 5 ns; sel <= '1'; ad <= to_unsigned(4 + r, 4); we <= w; din <= to_unsigned(v, 8);
      wait until rising_edge(clk) and phase_f = '1';
    end;
    procedure solta is begin
      wait for 5 ns; sel <= '0'; we <= '0';
      loop wait until rising_edge(clk) and phase_f = '1'; exit when pausa = '0'; end loop;
    end;
    procedure poe(r, v : integer) is begin bus1(r, '1', v); solta; end;
    procedure ender(e : integer) is begin poe(1, e / 256); poe(2, e mod 256); end;
    procedure le(v : out integer) is begin bus1(3, '0', 0); v := to_integer(dout); solta; end;
    procedure conf(e, v : integer) is variable x : integer; begin ender(e); le(x);
      assert x = v report "em " & integer'image(e) & ": " & integer'image(x) & " esperado " & integer'image(v) severity failure; end;
    variable x : integer;
  begin
    wait for 1 us; rstn <= '1'; reset <= '1'; wait for 260 us; reset <= '0';
    wait until rising_edge(clk) and pausa = '1'; solta;
    poe(0, 128); poe(0, 3);
    bus1(0, '0', 0); assert dout = 3 report "modo" severity failure; solta;
    conf(16#17#, 7); conf(16#18#, 16#D0#); conf(16#1A#, 16#55#); conf(16#1B#, 16#55#); conf(16#72F#, 0); conf(16#405#, 0);
    -- buffer com auto-incremento e volta no fim
    ender(16#5F00#); for i in 0 to 299 loop poe(3, (i * 7) mod 256); end loop;
    ender(16#5F00#); for i in 0 to 299 loop le(x); assert x = (i * 7) mod 256 report "buffer" severity failure; end loop;
    conf(16#4000#, (256 * 7) mod 256);
    conf(16#520#, 8); conf(16#521#, 0); conf(16#526#, 0);           -- TX_FSR = 2 KB, RX_RSR = 0
    ender(16#524#); poe(3, 1); poe(3, 16#2C#);                      -- TX_WR = 300
    ender(16#501#); poe(3, 16#20#);                                 -- SEND
    conf(16#520#, 6); conf(16#521#, 16#D4#); conf(16#501#, 16#20#);
    apple <= true; wait until esp;
    conf(16#501#, 0); conf(16#520#, 8); conf(16#521#, 0); conf(16#502#, 16#14#); conf(16#15#, 2); conf(16#503#, 16#17#);
    conf(16#526#, 2); conf(16#527#, 1);
    ender(16#6800#); for i in 0 to 15 loop le(x); assert x = 200 + i report "rx " & integer'image(x) severity failure; end loop;
    ender(16#528#); poe(3, 1); poe(3, 0); ender(16#501#); poe(3, 16#40#);   -- RECV de 256
    conf(16#526#, 1); conf(16#527#, 1); conf(16#501#, 0);
    ender(16#502#); poe(3, 16#04#); conf(16#502#, 16#10#);
    report "uthernet: todos os testes passaram"; fim <= true; wait;
  end process;

  -- o ESP-01: relogio proprio, 0,2 % fora do da FPGA
  process
    constant TB : time := 350.7 ns;
    type v_t is array (0 to 255) of integer;
    variable d : v_t;
    variable x : integer;
    procedure tx(o : integer) is variable s : unsigned(7 downto 0); begin
      s := to_unsigned(o, 8); etx <= '0'; wait for TB;
      for n in 0 to 7 loop etx <= s(n); wait for TB; end loop; etx <= '1'; wait for TB; end;
    procedure rx(o : out integer) is variable r : unsigned(7 downto 0); begin
      if erx = '1' then wait until erx = '0' for 60 us; end if; assert erx = '0' report "sem resposta" severity failure;
      wait for TB * 1.5; for n in 0 to 7 loop r(n) := erx; wait for TB; end loop;
      assert erx = '1' report "parada" severity failure; o := to_integer(r); end;
    procedure cab(c, e, n : integer) is begin tx(16#5A#); tx(16#A5#); tx(n mod 256); tx(c); tx(e / 256); tx(e mod 256); end;
    procedure le(e, n : integer) is begin cab(3, e, n); for i in 0 to n - 1 loop rx(d(i)); end loop; end;
    procedure poe(e, n : integer) is begin cab(2, e, n); for i in 0 to n - 1 loop tx(d(i)); end loop; end;
    procedure poe1(e, v : integer) is begin d(0) := v; poe(e, 1); end;
    procedure poe2(e, v : integer) is begin d(0) := v / 256; d(1) := v mod 256; poe(e, 2); end;
    variable t0 : time;
  begin
    wait until aviso = '1' and apple;
    -- lixo do bootloader (74880 bps) e pacotes quebrados
    for i in 1 to 20 loop etx <= '0'; wait for 13.35 us * (i mod 5 + 1); etx <= '1'; wait for 13.35 us * (i mod 3 + 1); end loop;
    tx(16#5A#); tx(16#5A#); tx(0); tx(16#A5#); tx(16#5A#); tx(16#A5#); tx(4); tx(16#77#);
    cab(2, 16#5F00#, 10); tx(1); wait for 500 us;                  -- cortado no meio
    d(0) := 0; poe(16#5F00#, 1);                                   -- refaz o byte estragado (valia 0)
    le(32768, 3); assert d(0) = 16#12# and d(1) = 16#A5# and d(2) = 3 report "estado " & integer'image(d(0)) severity failure;
    le(16#802C#, 2); assert d(0) = 1 and d(1) = 16#2C# severity failure;
    t0 := now; le(16#5F00#, 256);
    for i in 0 to 255 loop assert d(i) = (i * 7) mod 256 report "leitura " & integer'image(i) & " " & integer'image(d(i)) severity failure; end loop;
    report "leitura de 256 bytes: " & time'image(now - t0);
    for i in 0 to 255 loop d(i) := (i * 13 + 5) mod 256; end loop;
    t0 := now; poe(16#7000#, 256); report "gravacao de 256 bytes: " & time'image(now - t0);
    le(16#7000#, 256); for i in 0 to 255 loop assert d(i) = (i * 13 + 5) mod 256 report "volta " & integer'image(i) severity failure; end loop;
    for i in 0 to 15 loop d(i) := 200 + i; end loop; poe(16#6800#, 16);
    poe2(16#802A#, 300); poe2(16#8028#, 513); poe1(16#503#, 16#17#); poe1(16#8005#, 16#14#); poe1(16#501#, 0); poe1(32768, 16#12#);
    le(32768, 1); assert d(0) = 0 severity failure;
    assert aviso = '0' report "aviso" severity failure;
    esp <= true; wait;
  end process;
end;

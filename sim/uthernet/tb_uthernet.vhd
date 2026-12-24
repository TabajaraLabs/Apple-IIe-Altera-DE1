-- Uthernet II com a SDRAM de verdade (modelo) e um mestre SPI no lugar do ESP8266
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_uthernet is end;

architecture t of tb_uthernet is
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

  -- o ESP8266
  process
    procedure b(o : integer; i : out integer) is variable s, r : unsigned(7 downto 0); begin
      s := to_unsigned(o, 8);
      for n in 7 downto 0 loop mosi <= s(n); wait for 200 ns; sck <= '1'; r(n) := miso; wait for 200 ns; sck <= '0'; end loop;
      i := to_integer(r); end;
    variable x : integer;
    procedure ini(c, e : integer) is begin csn <= '0'; wait for 400 ns; b(c, x); b(e / 256, x); b(e mod 256, x); if c = 3 then b(0, x); end if; end;
    procedure fimm is begin wait for 400 ns; csn <= '1'; wait for 1500 ns; end;
  begin
    wait until aviso = '1' and apple;
    ini(3, 32768); b(0, x); assert x = 16#12# report "estado " & integer'image(x) severity failure; b(0, x); assert x = 16#A5# severity failure; b(0, x); assert x = 3 severity failure; fimm;
    ini(3, 16#802C#); b(0, x); assert x = 1 severity failure; b(0, x); assert x = 16#2C# severity failure; fimm;      -- tx_alvo do socket 1
    ini(3, 16#5F00#); for i in 0 to 255 loop b(0, x); assert x = (i * 7) mod 256 report "leitura do ESP" severity failure; end loop; fimm;
    ini(2, 16#6800#); for i in 0 to 15 loop b(200 + i, x); end loop; fimm;
    ini(2, 16#802A#); b(1, x); b(16#2C#, x); fimm;                 -- tx_rd
    ini(2, 16#8028#); b(2, x); b(1, x); fimm;                      -- rx_wr
    ini(2, 16#503#); b(16#17#, x); fimm;                           -- SR = ligado
    ini(2, 16#8005#); b(16#14#, x); fimm;                          -- IR
    ini(2, 16#501#); b(0, x); fimm;
    ini(2, 32768); b(16#12#, x); fimm;
    assert aviso = '0' report "aviso" severity failure;
    esp <= true; wait;
  end process;
end;

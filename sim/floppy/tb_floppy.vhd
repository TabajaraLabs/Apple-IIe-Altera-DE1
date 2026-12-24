library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use std.textio.all;
entity tb is end;
architecture t of tb is
  signal clk, phase_f, parado, we, sel, pausa, troca, tdrive, ejeta : std_logic := '0';
  signal rstn : std_logic := '0';
  signal a : unsigned(3 downto 0) := x"0"; signal din, dout : unsigned(7 downto 0) := x"00";
  signal timg : unsigned(4 downto 0) := "00000";
  signal ta : unsigned(8 downto 0); signal tq : unsigned(7 downto 0);
  signal livre, uso, cs, go, ocup, fr, fk, gira, sck, mosi, csn : std_logic; signal miso : std_logic := '1';
  signal tx, rx, fq : unsigned(7 downto 0); signal fa : unsigned(21 downto 0);
  signal t1, t2 : unsigned(5 downto 0);
  type img_t is array (0 to 143359) of integer range 0 to 255;
  type cf is file of character;
  impure function carrega(n : string) return img_t is file f : cf open read_mode is n; variable ch : character; variable r : img_t;
  begin for i in r'range loop read(f, ch); r(i) := character'pos(ch); end loop; return r; end;
  shared variable img : img_t := carrega("img.bin");
  shared variable sd : img_t := carrega("img.bin");
  signal fim : boolean := false;
  signal nsd : integer := 0;
begin
  clk <= not clk after 35 ns when not fim else '0';
  process(clk) variable k : integer := 0; begin if rising_edge(clk) then
    if k = 13 then k := 0; else k := k+1; end if;
    if k = 13 then phase_f <= '1'; else phase_f <= '0'; end if;
    if phase_f = '1' then parado <= pausa; end if; end if; end process;
  dut : entity work.floppy generic map (12) port map (clk=>clk,rstn=>rstn,reset=>'0',phase_f=>phase_f,parado=>parado,a=>a,din=>din,we=>we,
    dev_sel=>sel,dout=>dout,pausa=>pausa,troca=>troca,tdrive=>tdrive,timg=>timg,ejeta=>ejeta,tem_disco=>open,t_a=>ta,t_q=>tq,
    sd_livre=>livre,uso=>uso,sd_cs=>cs,sd_go=>go,sd_tx=>tx,sd_rx=>rx,sd_ocup=>ocup,sd_hc=>'1',
    fl_req=>fr,fl_a=>fa,fl_q=>fq,fl_ack=>fk,girando=>gira,leds=>open,trilha1=>t1,trilha2=>t2);
  spi : entity work.sd_spi port map (clk=>clk,wr=>'0',start=>'0',a0=>'0',din=>x"00",dout=>open,dono=>uso,d_cs=>cs,d_go=>go,d_tx=>tx,
    ocup=>ocup,livre=>livre,rx_q=>rx,sd_clk=>sck,sd_mosi=>mosi,sd_cs_n=>csn,sd_miso=>miso);
  -- tabela: imagem 1 = flash (bloco 2, DSK), 2 = SD em 1000 (PO)
  process(clk) variable q : integer; begin if rising_edge(clk) then
    q := 0; case to_integer(ta) is when 27 => q := 16#C0#; when 28 => q := 2; when 43 => q := 16#A0#; when 44 => q := 16#E8#; when 45 => q := 3; when others => null; end case;
    tq <= to_unsigned(q,8); end if; end process;
  process(clk) variable k : integer := 0; begin if rising_edge(clk) then fk <= '0';
    if fr = '1' then k := 9; elsif k /= 0 then k := k-1; if k = 0 then fk <= '1'; assert fa(21 downto 18) = 2; fq <= to_unsigned(img(to_integer(fa(17 downto 0))),8); end if; end if; end if; end process;
  -- cartao SD
  process
    variable b, r : unsigned(7 downto 0); variable lb : integer; variable ar : unsigned(31 downto 0);
    procedure tr(o : unsigned(7 downto 0)) is begin
      for i in 7 downto 0 loop miso <= o(i); wait until rising_edge(sck) or csn='1'; if csn='1' then return; end if; b(i) := mosi; wait until falling_edge(sck) or csn='1'; end loop; end;
  begin
    miso <= '1'; if csn /= '0' then wait until csn = '0'; end if;
    tr(x"FF"); 
    if csn='0' and (b = x"51" or b = x"58") then r := b;
      for i in 3 downto 0 loop tr(x"FF"); ar(i*8+7 downto i*8) := b; end loop; tr(x"FF");
      lb := to_integer(ar) - 1000; assert lb >= 0 and lb < 280 report "lba" severity failure;
      nsd <= nsd + 1; tr(x"FF"); tr(x"00");
      if r = x"51" then tr(x"FF"); tr(x"FF"); tr(x"FE"); for i in 0 to 511 loop tr(to_unsigned(sd(lb*512+i),8)); end loop; tr(x"12"); tr(x"34");
      else loop tr(x"FF"); exit when b = x"FE"; end loop;
        for i in 0 to 511 loop tr(x"FF"); sd(lb*512+i) := to_integer(b); end loop; tr(x"FF"); tr(x"FF"); tr(x"E5"); for i in 1 to 20 loop tr(x"00"); end loop; end if;
    end if;
  end process;
  process
    procedure ciclo is begin wait until rising_edge(clk) and phase_f='1' and parado='0'; end;
    procedure ac(r : integer; w : std_logic := '0'; v : integer := 0) is begin
      wait for 1 ns; sel <= '1'; a <= to_unsigned(r,4); we <= w; din <= to_unsigned(v,8); ciclo; wait for 1 ns; sel <= '0'; we <= '0'; ciclo; ciclo; ciclo; end;
    procedure le(n : integer; nome : string) is file f : text open write_mode is nome; variable l : line; variable v : integer; begin
      ac(14); ac(12); for i in 1 to n loop
        loop wait for 1 ns; sel <= '1'; a <= x"C"; wait until rising_edge(clk) and phase_f='1' and parado='0'; v := to_integer(dout); wait for 1 ns; sel <= '0'; ciclo; ciclo; exit when v >= 128; end loop;
        write(l,v); writeline(f,l); end loop; end;
    procedure anda(de, para : integer) is variable h : integer := de*2; begin
      while h /= para*2 loop if h < para*2 then h := h+1; else h := h-1; end if;
        ac((h mod 4)*2+1); for i in 1 to 20 loop ciclo; end loop; ac(((h+4*8) mod 4)*2); end loop; end;
    procedure grava(nome : string) is file f : text open read_mode is nome; variable l : line; variable v : integer; begin
      ac(13); ac(14); assert dout(7)='0'; readline(f,l); read(l,v); ac(15,'1',v); ac(12);
      while not endfile(f) loop readline(f,l); read(l,v); for i in 1 to 24 loop ciclo; end loop; ac(13,'1',v); ac(12); end loop;
      ac(14); ac(12); end;
    procedure acha(s : integer) is variable h1,h2,h3,v,n : integer := 0; variable x5 : integer; begin
      n := 0; loop loop wait for 1 ns; sel<='1'; a<=x"C"; wait until rising_edge(clk) and phase_f='1' and parado='0'; v := to_integer(dout); wait for 1 ns; sel<='0'; ciclo; ciclo; exit when v>=128; end loop;
        if h2=16#D5# and h3=16#AA# and v=16#96# then n := 1; elsif n /= 0 then n := n+1; end if;
        if n = 6 then x5 := v; end if;
        if n = 7 and to_integer((to_unsigned(x5*2+1,8)) and to_unsigned(v,8)) = s then n := 20; end if;
        if n = 12 then n := 0; end if; exit when n = 26; h2 := h3; h3 := v; end loop; end;
    procedure espera_fim is begin wait until gira='0'; for i in 1 to 60 loop ciclo; end loop; end;
    file fo : cf open write_mode is "sd_out.bin";
  begin
    wait for 1 us; rstn <= '1'; wait until rising_edge(clk);
    timg <= "00001"; troca <= '1'; wait until rising_edge(clk); troca <= '0'; wait for 60 us;
    timg <= "00010"; tdrive <= '1'; troca <= '1'; wait until rising_edge(clk); troca <= '0'; wait for 60 us;
    ac(10); ac(9); ac(0); anda(0,5); assert t1 = 5 report "trilha" severity failure;
    le(6700,"l1.txt"); report "lida flash";
    ac(11); anda(0,3); le(6700,"l2.txt"); report "lida sd";
    acha(4); grava("w1.txt"); le(6700,"l3.txt"); report "gravada";
    anda(3,4); ac(14); grava("w2.txt"); le(500,"l5.txt"); report "formatada"; le(6700,"l4.txt");
    ac(8); espera_fim; wait for 40 ms; assert uso = '0' report "preso" severity failure;
    for i in sd'range loop write(fo, character'val(sd(i))); end loop; file_close(fo);
    report "blocos SD: " & integer'image(nsd); fim <= true; wait;
  end process;
end;

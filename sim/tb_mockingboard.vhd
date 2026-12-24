-- Teste da Mockingboard: portas, AY, tom, timers e interrupcao
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity tb_mockingboard is end;
architecture t of tb_mockingboard is
  signal clk, r, f, reset, we, io, irq_n, frame : std_logic := '0';
  signal a : unsigned(15 downto 0) := x"0000";
  signal d, q : unsigned(7 downto 0) := x"00";
  signal l, rr : unsigned(9 downto 0);
  signal ol, orr : unsigned(15 downto 0);
  signal fl, fr : signed(15 downto 0);
  signal fim : boolean := false;
  signal ciclo : integer := 0;
begin
  clk <= not clk after 35 ns when not fim else '0';
  u : entity work.mockingboard port map (clk, r, f, reset, a, d, we, io, q, irq_n, l, rr, fl, fr);
  m : entity work.audio_mix port map (clk, frame, "00", '0', l, rr, fl, fr, ol, orr);
  process begin
    while not fim loop
      for i in 0 to 13 loop
        r <= '0'; f <= '0';
        if i = 6 then r <= '1'; end if;
        if i = 13 then f <= '1'; end if;
        wait until rising_edge(clk);
        if i = 13 then ciclo <= ciclo + 1; end if;
      end loop;
    end loop; wait;
  end process;
  process begin
    while not fim loop
      for i in 1 to 383 loop wait until rising_edge(clk); end loop;
      frame <= '1'; wait until rising_edge(clk); frame <= '0';
    end loop; wait;
  end process;
  process
    procedure fimciclo is begin
      loop wait until rising_edge(clk); exit when f = '1'; end loop;
    end;
    procedure w(ad, v : integer) is begin
      a <= to_unsigned(16#C400# + ad, 16); d <= to_unsigned(v, 8); we <= '1'; io <= '1';
      fimciclo; io <= '0'; we <= '0'; a <= x"0300";
    end;
    procedure rd(ad : integer; variable v : out integer) is begin
      a <= to_unsigned(16#C400# + ad, 16); we <= '0'; io <= '1';
      fimciclo; v := to_integer(q); io <= '0'; a <= x"0300";
    end;
    procedure ay(b, rg, v : integer) is begin
      w(b+1, rg); w(b, 7); w(b, 4); w(b+1, v); w(b, 6); w(b, 4);
    end;
    variable v, v2, t0, n : integer;
    variable ant : std_logic;
    variable mx, mn : integer;
  begin
    reset <= '1'; for i in 1 to 4 loop fimciclo; end loop; reset <= '0'; fimciclo;
    rd(1, v); assert v = 255 report "porta A em repouso" severity failure;
    for b in 0 to 1 loop
      w(b*128+3, 255); w(b*128+2, 7);
      w(b*128+1, 16#5A#); fimciclo; rd(b*128+1, v); assert v = 16#5A# report "ORA" severity failure;
      w(b*128, 0); w(b*128, 4);
      ay(b*128, 0, 16#7F#); ay(b*128, 1, 0); ay(b*128, 7, 16#3E#); ay(b*128, 8, 15);
      -- le de volta o registrador 0
      w(b*128+1, 0); w(b*128, 7); w(b*128, 4); w(b*128+3, 0); w(b*128, 5); fimciclo;
      rd(b*128+1, v); assert v = 16#7F# report "leitura do AY " & integer'image(v) severity failure;
      w(b*128, 4); w(b*128+3, 255);
    end loop;
    -- frequencia: 1 periodo = 16 * 127 ciclos = 2032
    mx := -99999; mn := 99999;
    wait until l > 100; wait until l = 0; t0 := ciclo; wait until l > 100; wait until l = 0;
    report "periodo do tom = " & integer'image(ciclo - t0) & " ciclos (esperado 2032)";
    assert abs(ciclo - t0 - 2032) < 10 severity failure;
    for i in 1 to 60000 loop fimciclo;
      if to_integer(signed(ol)) > mx then mx := to_integer(signed(ol)); end if;
      if to_integer(signed(ol)) < mn then mn := to_integer(signed(ol)); end if;
    end loop;
    report "audio: " & integer'image(mn) & " a " & integer'image(mx);
    -- timer 1: N=$0010, le o contador logo depois
    w(4, 16#10#); w(5, 0); rd(4, v); rd(4, v2);
    report "T1 1o e 2o ciclo apos a carga de $10: " & integer'image(v) & " " & integer'image(v2);
    w(16#E#, 16#C0#); w(4, 16#10#); w(5, 0); t0 := ciclo; wait until irq_n = '0';
    report "IRQ do T1 com N=16: " & integer'image(ciclo - t0) & " ciclos";
    rd(4, v); fimciclo; assert irq_n = '1' report "IRQ nao limpou" severity failure;
    -- fala: fonema de 1 quadro na taxa F (4096 ciclos) no chip 1, aviso no CA1 da 2a 6522
    w(16#8E#, 16#7F#); w(16#8C#, 0); w(16#8E#, 16#82#);
    w(16#43#, 16#80#); w(16#42#, 16#F8#); w(16#44#, 16#E9#); w(16#41#, 16#60#); w(16#40#, 16#C0#);
    w(16#43#, 16#5C#); t0 := ciclo;
    rd(16#40#, v); assert v = 0 report "A/R cedo" severity failure;
    wait until irq_n = '0';
    report "fala: A/R depois de " & integer'image(ciclo - t0) & " ciclos (4096)";
    rd(16#40#, v); assert v = 128 report "bit 7 do A/R" severity failure;
    w(16#41#, 16#60#); rd(16#40#, v); assert v = 0 report "R1 nao reconheceu" severity failure;
    w(16#8D#, 2); fimciclo; assert irq_n = '1' report "CA1 nao limpou" severity failure;
    t0 := ciclo; wait until irq_n = '0';
    report "fala: repeticao em " & integer'image(ciclo - t0) & " ciclos";
    reset <= '1'; fimciclo; reset <= '0'; for i in 1 to 40 loop fimciclo; end loop;
    assert l = 0 and rr = 0 report "som apos o reset" severity failure;
    report "mockingboard: testes passaram"; fim <= true; wait;
  end process;
end;

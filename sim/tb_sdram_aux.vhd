library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_sdram_aux is end;

architecture t of tb_sdram_aux is
  signal clk, clk_ram : std_logic := '0';
  signal rstn, phase_r, phase_f, req, we : std_logic := '0';
  signal addr : unsigned(22 downto 0) := (others => '0');
  signal din, dout : unsigned(7 downto 0) := x"00";
  signal a : std_logic_vector(11 downto 0);
  signal ba : std_logic_vector(1 downto 0);
  signal cs, ras, cas, wen, cke, dclk, ldqm, udqm : std_logic;
  signal dq : std_logic_vector(15 downto 0) := (others => 'Z');
  signal fim : boolean := false;
begin
  clk <= not clk after 35 ns when not fim else '0';
  -- o PLL adianta 3 ns; os atrasos dos pinos (~6 ns) entram no dado lido
  clk_ram <= transport clk after 67 ns;
  u : entity work.sdram_aux port map (clk, clk_ram, rstn, phase_r, phase_f, req, we, addr, din, dout,
    a, ba, cs, ras, cas, wen, cke, dclk, ldqm, udqm, dq);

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

  estimulo : process
    procedure ciclo(w : std_logic; ad : integer; d : integer; ler : boolean := false) is
    begin
      -- PHI0 baixo por 7 relogios, alto por 7
      we <= w; addr <= to_unsigned(ad, 23); din <= to_unsigned(d mod 256, 8); req <= '1';
      for i in 1 to 6 loop wait until rising_edge(clk); end loop;
      phase_r <= '1'; wait until rising_edge(clk); phase_r <= '0';
      for i in 1 to 6 loop wait until rising_edge(clk); end loop;
      phase_f <= '1';
      if ler then
        assert dout = to_unsigned(d mod 256, 8)
          report "leitura errada em " & integer'image(ad) & ": " & integer'image(to_integer(dout)) severity failure;
      end if;
      wait until rising_edge(clk); phase_f <= '0';
      req <= '0';
    end procedure;
    type lista_t is array (0 to 9) of integer;
    constant l : lista_t := (65536, 65537, 69632, 131072, 196609, 1048576, 2097153, 4194304, 8388606, 8388607);
  begin
    wait for 200 ns; rstn <= '1';
    for i in 1 to 3100 loop wait until rising_edge(clk); end loop;
    for i in l'range loop ciclo('1', l(i), 17 * i + 3); end loop;
    for i in l'range loop ciclo('0', l(i), 17 * i + 3, true); end loop;
    for i in 0 to 700 loop ciclo('1', 65536 + i * 511, i); ciclo('0', 65536 + i * 511, i, true); end loop;
    report "sdram_aux: todos os testes passaram";
    fim <= true; wait;
  end process;
end;

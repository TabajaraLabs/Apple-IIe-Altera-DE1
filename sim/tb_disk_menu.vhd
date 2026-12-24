library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_disk_menu is end;

architecture t of tb_disk_menu is
  signal clk : std_logic := '0';
  signal reset, name_we, take, pause : std_logic := '0';
  signal btn1, btn2, blank, vs : std_logic := '1';
  signal key : unsigned(7 downto 0) := x"00";
  signal nimg : unsigned(5 downto 0) := "010010";
  signal boot6, troca, tdrive, esc_we : std_logic := '0';
  signal timg : unsigned(4 downto 0);
  signal f_tem : std_logic_vector(1 downto 0) := "00";
  signal tr_n : integer := 0;
  signal name_a : unsigned(8 downto 0) := (others => '0');
  signal name_d : unsigned(7 downto 0) := (others => '0');
  signal s1, s2 : unsigned(2 downto 0);
  signal rgb : std_logic_vector(11 downto 0);
  signal fim : boolean := false;
begin
  clk <= not clk after 35 ns when not fim else '0';
  u : entity work.disk_menu generic map (DEB_BITS => 3) port map (
    clk => clk, reset => reset, btn1 => btn1, btn2 => btn2, key => key, key_take => take,
    nimg => nimg, name_we => name_we, name_a => name_a, name_d => name_d,
    f_uso => '0', f_a => (others => '0'), t_q => open, esc_we => esc_we, esc_dr => '1', esc_im => "00100", sel_ini => '0',
    boot6 => boot6, f_tem => f_tem, troca => troca, tdrive => tdrive, timg => timg,
    sel1 => s1, sel2 => s2, pause => pause, blank => blank, vs => vs,
    rgb_in => x"000", rgb_out => rgb);

  process (clk) begin if rising_edge(clk) and troca = '1' then tr_n <= tr_n + 1; end if; end process;

  process
    procedure tick(n : integer := 1) is
    begin
      for i in 1 to n loop wait until rising_edge(clk); end loop;
    end procedure;
    procedure aperta(signal b : out std_logic) is
    begin
      b <= '0'; tick(30); b <= '1'; tick(30);
    end procedure;
    procedure tecla(c : integer) is
    begin
      key <= to_unsigned(128 + c, 8);
      wait until take = '1' for 2 us;
      assert take = '1' report "tecla nao consumida" severity failure;
      tick; key <= to_unsigned(c, 8); tick(6);
    end procedure;
    procedure nomes is
      constant s : string := "DISCO1  HDVDISCO2  IMGTOTALR~1HDVPRODOS~1PO STARCPM1PO WORDSTARDSK";
      variable o : integer;
    begin
      for i in 0 to 17 loop
        for k in 0 to 15 loop
          name_a <= to_unsigned(i * 16 + k, 9);
          if i < 3 then o := i; elsif i = 3 then o := 16#A0#; else o := 16#F0#; end if;
          if k = 11 then name_d <= to_unsigned(o, 8);
          elsif k > 11 then name_d <= x"00";
          elsif i < 6 then name_d <= to_unsigned(character'pos(s(1 + i * 11 + k)), 8);
          else name_d <= to_unsigned(65 + i, 8); end if;
          name_we <= '1'; tick; name_we <= '0';
        end loop;
      end loop;
    end procedure;
    procedure quadro(nome : string) is
      file f : text open write_mode is nome;
      variable l : line;
    begin
      vs <= '0'; blank <= '1'; tick(4); vs <= '1'; tick(4);
      for y in 0 to 191 loop
        blank <= '0'; tick;
        for x in 0 to 559 loop
          tick;
          write(l, to_integer(unsigned(rgb(7 downto 4))));
          write(l, ' ');
        end loop;
        writeline(f, l);
        blank <= '1'; tick(4);
      end loop;
    end procedure;
  begin
    tick(4); nomes;
    assert pause = '0' and s1 = 0 and s2 = 1 report "inicio" severity failure;
    aperta(btn1); assert pause = '1' report "abre" severity failure;
    tick(10); tecla(10); tecla(10); quadro("menu1.txt"); tecla(13); tick(10);
    assert pause = '0' and s1 = 2 and s2 = 1 and boot6 = '0' and tr_n = 0 report "HD no drive 1" severity failure;
    aperta(btn2); tecla(16#35#); tecla(13); tick(10); f_tem <= "10";      -- 5: disquete no drive 2
    assert tr_n = 1 and tdrive = '1' and timg = 4 and boot6 = '0' and s2 = 1 report "disquete no 2" severity failure;
    aperta(btn1); tecla(16#34#); tecla(13); tick(10); f_tem <= "11";      -- 4: disquete no drive 1
    assert tr_n = 2 and tdrive = '0' and timg = 3 and boot6 = '1' and s1 = 2 report "disquete no 1" severity failure;
    aperta(btn1); quadro("menu2.txt"); tecla(27);
    assert pause = '0' and tr_n = 2 report "esc" severity failure;
    aperta(btn2); tecla(16#31#); tecla(11); quadro("menu3.txt"); tecla(27);   -- volta para o fim: pagina 2
    aperta(btn1); tecla(16#31#); tecla(13); tick(10);
    assert s1 = 0 and boot6 = '0' report "HD de novo" severity failure;
    esc_we <= '1'; tick; esc_we <= '0'; tick(10);
    assert tr_n = 3 and tdrive = '1' and timg = 4 report "$C0FF" severity failure;
    aperta(btn1); reset <= '1'; tick(2); reset <= '0'; tick(2);
    assert pause = '0' report "reset" severity failure;
    report "disk_menu: todos os testes passaram";
    fim <= true;
    wait;
  end process;
end;

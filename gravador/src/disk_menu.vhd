-- disk_menu - janela de escolha das imagens de disco (por cima do video) - v1.06
-- KEY3 abre a janela do drive 1, KEY2 a do drive 2.  Com a janela aberta o
-- processador fica parado.  Setas (ou o mesmo botao) movem a barra, 1..8
-- escolhe direto, ENTER confirma, ESC sai sem trocar.  Reset fecha a janela.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity disk_menu is
  generic (DEB_BITS : integer := 18);                  -- ~18 ms a 14 MHz
  port (
    clk, reset : in std_logic;
    btn1, btn2 : in std_logic;                         -- 0 = apertado
    key : in unsigned(7 downto 0);                     -- bit 7 = tecla nova
    key_take : out std_logic;                          -- consome a tecla
    nimg : in unsigned(3 downto 0);                    -- imagens no cartao
    name_we : in std_logic;                            -- nomes: 16 por imagem
    name_a : in unsigned(6 downto 0);
    name_d : in unsigned(5 downto 0);                  -- ASCII(5..0)
    sel1, sel2 : out unsigned(2 downto 0);
    pause : out std_logic;
    blank, vs : in std_logic;                          -- video de 15 kHz
    rgb_in : in std_logic_vector(11 downto 0);
    rgb_out : out std_logic_vector(11 downto 0));
end entity;

architecture rtl of disk_menu is
  constant X0 : integer := 88;                         -- janela de 24 x 12 letras
  constant Y0 : integer := 48;

  signal s1 : unsigned(2 downto 0) := "000";
  signal s2 : unsigned(2 downto 0) := "001";
  signal aberto : std_logic := '0';
  signal drive : std_logic := '0';
  signal cur : unsigned(2 downto 0) := "000";
  signal limpa : unsigned(2 downto 0) := "000";
  signal take, take_d : std_logic := '0';

  signal b_s, b_ok : std_logic_vector(1 downto 0) := "11";
  type deb_t is array (0 to 1) of unsigned(DEB_BITS - 1 downto 0);
  signal deb : deb_t := (others => (others => '0'));
  signal aperta : std_logic_vector(1 downto 0) := "00";

  type nomes_t is array (0 to 127) of unsigned(5 downto 0);
  signal nomes : nomes_t := (others => "100000");
  attribute ramstyle : string;
  attribute ramstyle of nomes : signal is "logic";

  signal x : unsigned(9 downto 0) := (others => '0');
  signal y : unsigned(8 downto 0) := (others => '0');
  signal blank_d : std_logic := '1';
  signal fa : unsigned(8 downto 0);
  signal fq : std_logic_vector(7 downto 0);
  signal dentro, inv, dentro_q, inv_q : std_logic := '0';
  signal fx_q : unsigned(2 downto 0);

  function cod(c : character) return unsigned is
  begin
    return to_unsigned(character'pos(c) mod 64, 6);
  end function;

  function letra(s : string; i : integer) return unsigned is
  begin
    if i >= 0 and i < s'length then return cod(s(s'low + i)); end if;
    return cod(' ');
  end function;
begin
  sel1 <= s1;
  sel2 <= s2;
  pause <= aberto;
  key_take <= take;

  process (clk)
  begin
    if rising_edge(clk) then
      if name_we = '1' then nomes(to_integer(name_a)) <= name_d; end if;
    end if;
  end process;

  -- botoes com filtro de repique
  process (clk)
  begin
    if rising_edge(clk) then
      b_s <= btn2 & btn1;
      aperta <= "00";
      for i in 0 to 1 loop
        if b_s(i) = b_ok(i) then deb(i) <= (others => '0');
        else
          deb(i) <= deb(i) + 1;
          if deb(i) = (deb(i)'range => '1') then
            b_ok(i) <= b_s(i);
            aperta(i) <= not b_s(i);
          end if;
        end if;
      end loop;
    end if;
  end process;

  process (clk)
    variable prox, ant : unsigned(2 downto 0);
    variable k : unsigned(6 downto 0);
    variable d : integer range 0 to 127;
  begin
    if rising_edge(clk) then
      take <= '0';
      take_d <= take;
      -- o cartao foi lido de novo: corrige escolhas que nao existem mais
      if nimg /= 0 then
        if resize(s1, 4) >= nimg then s1 <= "000"; end if;
        if resize(s2, 4) >= nimg then s2 <= "000"; end if;
      end if;

      if resize(cur, 4) + 1 >= nimg then prox := "000"; else prox := cur + 1; end if;
      if cur = 0 then ant := resize(nimg - 1, 3); else ant := cur - 1; end if;

      if reset = '1' or nimg = 0 then
        aberto <= '0';
        limpa <= "000";
      elsif aperta /= "00" then
        if aberto = '1' and drive = aperta(1) then
          cur <= prox;                                  -- mesmo botao: proxima
        else
          aberto <= '1';
          drive <= aperta(1);
          if aperta(1) = '0' then cur <= s1; else cur <= s2; end if;
          if aberto = '0' then limpa <= "111"; end if;  -- descarta tecla pendente
        end if;
      elsif aberto = '1' then
        if limpa /= 0 then limpa <= limpa - 1; end if;
        if key(7) = '1' and take = '0' and take_d = '0' then
          take <= '1';
          if limpa = 0 then
            k := key(6 downto 0);
            d := to_integer(k);
            case d is
              when 16#0B# | 16#08# => cur <= ant;       -- cima, esquerda
              when 16#0A# | 16#15# => cur <= prox;      -- baixo, direita
              when 16#0D# =>                            -- ENTER
                if drive = '0' then s1 <= cur; else s2 <= cur; end if;
                aberto <= '0';
              when 16#1B# => aberto <= '0';             -- ESC
              when 16#31# to 16#38# =>                  -- 1..8
                if to_unsigned(d - 16#31#, 4) < nimg then cur <= to_unsigned(d - 16#31#, 3); end if;
              when others => null;
            end case;
          end if;
        end if;
      end if;
    end if;
  end process;

  -- posicao do feixe na area visivel (x em 1/14 MHz, y em linhas)
  process (clk)
  begin
    if rising_edge(clk) then
      blank_d <= blank;
      if blank = '1' then x <= (others => '0'); else x <= x + 1; end if;
      if vs = '0' then y <= (others => '0');
      elsif blank = '1' and blank_d = '0' then y <= y + 1;
      end if;
    end if;
  end process;

  -- qual letra vai no ponto (x, y)
  process (x, y, aberto, drive, cur, nimg, s1, s2, nomes)
    variable wx : unsigned(9 downto 0);
    variable wy : unsigned(8 downto 0);
    variable col, lin, i : integer range 0 to 63;
    variable ch : unsigned(5 downto 0);
    variable v : std_logic;
    variable t : string(1 to 24);
  begin
    wx := x - X0;
    wy := y - Y0;
    col := to_integer(wx(9 downto 4));
    lin := to_integer(wy(8 downto 3));
    ch := cod(' ');
    v := '0';
    i := 0;
    if lin = 0 then
      v := '1';
      if drive = '0' then ch := letra("  DRIVE 1: ESCOLHA      ", col);
      else ch := letra("  DRIVE 2: ESCOLHA      ", col);
      end if;
    elsif lin = 11 then
      v := '1';
      ch := letra("  ENTER=OK    ESC=SAIR  ", col);
    elsif lin >= 2 and lin <= 9 then
      i := lin - 2;
      if i < to_integer(nimg) then
        if i = to_integer(cur) and col >= 1 and col <= 22 then v := '1'; end if;
        if col = 1 then
          if (drive = '0' and i = to_integer(s1)) or (drive = '1' and i = to_integer(s2)) then
            ch := cod('*');
          end if;
        elsif col = 3 then
          ch := to_unsigned(16#31# + (i mod 8), 6);
        elsif col >= 5 and col <= 12 then
          ch := nomes((i mod 8) * 16 + ((col - 5) mod 8));
        elsif col = 13 then
          ch := cod('.');
        elsif col >= 14 and col <= 16 then
          ch := nomes((i mod 8) * 16 + ((col - 6) mod 16));
        end if;
      end if;
    end if;
    if aberto = '1' and x >= X0 and x < X0 + 384 and y >= Y0 and y < Y0 + 96 then
      dentro <= '1';
    else
      dentro <= '0';
    end if;
    inv <= v;
    fa <= ch & wy(2 downto 0);
  end process;

  fonte : entity work.menu_font port map (clk => clk, a => fa, q => fq);

  process (clk)
  begin
    if rising_edge(clk) then
      dentro_q <= dentro;
      inv_q <= inv;
      fx_q <= resize(shift_right(x - X0, 1), 3);
    end if;
  end process;

  rgb_out <= rgb_in when dentro_q = '0' or blank = '1'
             else x"0D1" when (fq(to_integer(fx_q)) xor inv_q) = '1'
             else x"021";
end architecture;

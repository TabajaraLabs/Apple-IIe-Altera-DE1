-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- disk_menu - janela de escolha das imagens de disco (por cima do video) - v1.13
-- KEY3 abre a janela do drive 1, KEY2 a do drive 2.  Com a janela aberta o
-- processador fica parado.  Setas (ou o mesmo botao) movem a barra, 1..9 vai
-- direto, ENTER confirma, ESC sai sem trocar.  Reset fecha a janela.
-- A lista tem ate 32 imagens, 16 por pagina.  O tipo da imagem decide aonde ela
-- vai: .DSK entra no disquete (slot 6) e .HDV no HD (slot 7), no drive do botao.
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
    nimg : in unsigned(5 downto 0);                    -- imagens na lista
    -- tabela (16 bytes por imagem)
    name_we : in std_logic;
    name_a : in unsigned(8 downto 0);
    name_d : in unsigned(7 downto 0);
    f_uso : in std_logic;                              -- tabela lida pelo disquete
    f_a : in unsigned(8 downto 0);
    t_q : out unsigned(7 downto 0);
    -- escolhas
    esc_we, esc_dr : in std_logic;                     -- escolha por programa
    esc_im : in unsigned(4 downto 0);
    sel_ini : in std_logic;                            -- volta o HD a 1 e 2
    sel1, sel2 : out unsigned(2 downto 0);
    boot6 : out std_logic;
    f_tem : in std_logic_vector(1 downto 0);
    troca, tdrive : out std_logic;
    timg : out unsigned(4 downto 0);
    pause : out std_logic;
    blank, vs : in std_logic;                          -- video de 15 kHz
    rgb_in : in std_logic_vector(11 downto 0);
    rgb_out : out std_logic_vector(11 downto 0));
end entity;

architecture rtl of disk_menu is
  constant X0 : integer := 88;                         -- janela de 24 x 20 letras
  constant Y0 : integer := 16;

  signal s1 : unsigned(2 downto 0) := "000";
  signal s2 : unsigned(2 downto 0) := "001";
  -- h1/h2: imagem atual de cada HD.  f1/f2: a de cada disquete.  cur: linha da barra.
  -- s1/s2: o numero do HD para o slot 7.  b6: o ultimo escolhido no drive 1 foi disquete.
  signal h1, f1, f2, cur : unsigned(4 downto 0) := "00000";   -- posicao na lista
  signal h2 : unsigned(4 downto 0) := "00001";
  signal aberto, drive, b6 : std_logic := '0';
  signal limpa, busca : unsigned(2 downto 0) := "000";
  signal take, take_d : std_logic := '0';

  signal b_s, b_ok : std_logic_vector(1 downto 0) := "11";
  type deb_t is array (0 to 1) of unsigned(DEB_BITS - 1 downto 0);
  signal deb : deb_t := (others => (others => '0'));
  signal aperta : std_logic_vector(1 downto 0) := "00";

  type tab_t is array (0 to 511) of unsigned(7 downto 0);
  signal tab : tab_t := (others => x"00");
  signal ta, m_a : unsigned(8 downto 0);
  signal tq : unsigned(7 downto 0) := x"00";

  signal x : unsigned(9 downto 0) := (others => '0');
  signal y : unsigned(8 downto 0) := (others => '0');
  signal blank_d : std_logic := '1';
  signal fa : unsigned(8 downto 0);
  signal fq : std_logic_vector(7 downto 0);
  signal dentro, inv, dentro_q, inv_q, dentro_r, inv_r : std_logic := '0';
  signal ch, ch_q, ch2 : unsigned(5 downto 0) := (others => '0');
  signal fonte_t, fonte_q : natural range 0 to 2 := 0;   -- 0 texto, 1 nome, 2 tipo
  signal tcol, tcol_q : natural range 0 to 7 := 0;
  signal fx_q, fx_r, ly_q : unsigned(2 downto 0) := "000";

  -- Codigo do caractere na fonte do Apple IIe (64 caracteres, so maiusculas).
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
  boot6 <= b6;
  pause <= aberto;
  key_take <= take;
  t_q <= tq;

  -- tabela: escrita pelo slot 7; lida pela janela ou pelo disquete
  -- A tabela tem uma porta de leitura so.  Prioridade: disquete, opcoes, desenho.
  ta <= f_a when f_uso = '1' and aberto = '0' else cur & x"B" when busca /= 0 else m_a;
  process (clk)
  begin
    if rising_edge(clk) then
      if name_we = '1' then tab(to_integer(name_a)) <= name_d; end if;
      tq <= tab(to_integer(ta));
    end if;
  end process;

  -- botoes com filtro de repique
  process (clk)
  begin
    if rising_edge(clk) then
      b_s <= btn2 & btn1;
      aperta <= "00";
      -- O botao precisa ficar estavel ~18 ms para valer.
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
    variable prox, ant : unsigned(4 downto 0);
    variable d : integer range 0 to 127;
  begin
    if rising_edge(clk) then
      take <= '0';
      take_d <= take;
      troca <= '0';
      if sel_ini = '1' then s1 <= "000"; h1 <= "00000"; s2 <= "001"; h2 <= "00001"; end if;

      if resize(cur, 6) + 1 >= nimg then prox := "00000"; else prox := cur + 1; end if;
      if cur = 0 then ant := resize(nimg - 1, 5); else ant := cur - 1; end if;

      if reset = '1' or nimg = 0 then
        aberto <= '0';
        limpa <= "000";
        busca <= "000";
      elsif busca /= 0 then                             -- le as opcoes da escolhida
        busca <= busca - 1;
        if busca = 1 then
          aberto <= '0';
          if tq(7) = '1' then                           -- disquete
            troca <= '1'; tdrive <= drive; timg <= cur;
            if drive = '0' then f1 <= cur; b6 <= '1'; else f2 <= cur; end if;
          elsif drive = '0' then s1 <= tq(2 downto 0); h1 <= cur; b6 <= '0';
          else s2 <= tq(2 downto 0); h2 <= cur;
          end if;
        end if;
      -- Escolha feita por programa ($C0FF): segue o mesmo caminho da tecla ENTER.
      elsif esc_we = '1' and resize(esc_im, 6) < nimg then
        cur <= esc_im; drive <= esc_dr; busca <= "101";
      elsif aperta /= "00" then
        if aberto = '1' and drive = aperta(1) then
          cur <= prox;                                  -- mesmo botao: proxima
        else
          aberto <= '1';
          drive <= aperta(1);
          if aperta(1) = '0' then
            if b6 = '1' then cur <= f1; else cur <= h1; end if;
          elsif f_tem(1) = '1' then cur <= f2;
          else cur <= h2;
          end if;
          if aberto = '0' then limpa <= "111"; end if;  -- descarta tecla pendente
        end if;
      elsif aberto = '1' then
        if limpa /= 0 then limpa <= limpa - 1; end if;
        if resize(cur, 6) >= nimg then cur <= "00000"; end if;
        if key(7) = '1' and take = '0' and take_d = '0' then
          take <= '1';
          if limpa = 0 then
            d := to_integer(key(6 downto 0));
            case d is
              when 16#0B# | 16#08# => cur <= ant;       -- cima, esquerda
              when 16#0A# | 16#15# => cur <= prox;      -- baixo, direita
              when 16#0D# => busca <= "101";            -- ENTER
              when 16#1B# => aberto <= '0';             -- ESC
              when 16#31# to 16#39# =>                  -- 1..9
                if to_unsigned(d - 16#31#, 6) < nimg then cur <= to_unsigned(d - 16#31#, 5); end if;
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

  -- o que vai no ponto (x, y): texto fixo, letra do nome ou tipo da imagem
  process (x, y, aberto, drive, cur, nimg, h1, h2, f1, f2, f_tem)
    variable wx : unsigned(9 downto 0);
    variable wy : unsigned(8 downto 0);
    variable col, lin, n : integer range 0 to 63;
    variable i : unsigned(4 downto 0);
    variable k : integer range 0 to 15;
  begin
    -- Da posicao do feixe para coluna (letras de 16 pontos) e linha (8 linhas).
    wx := x - X0;
    wy := y - Y0;
    col := to_integer(wx(9 downto 4));
    lin := to_integer(wy(8 downto 3));
    ch <= cod(' ');
    inv <= '0';
    fonte_t <= 0;
    tcol <= 0;
    i := cur(4) & to_unsigned((lin - 2) mod 16, 4);
    n := to_integer(i) + 1;
    k := 11;
    if lin = 0 then
      inv <= '1';
      if drive = '0' then ch <= letra("  DRIVE 1: ESCOLHA      ", col);
      else ch <= letra("  DRIVE 2: ESCOLHA      ", col);
      end if;
      if nimg > 16 then
        if col = 20 then if cur(4) = '0' then ch <= cod('1'); else ch <= cod('2'); end if; end if;
        if col = 21 then ch <= cod('/'); end if;
        if col = 22 then ch <= cod('2'); end if;
      end if;
    elsif lin = 19 then
      inv <= '1';
      ch <= letra("  ENTER=OK    ESC=SAIR  ", col);
    elsif lin >= 2 and lin <= 17 and resize(i, 6) < nimg then
      if i = cur and col >= 1 and col <= 22 then inv <= '1'; end if;
      if col = 1 then
        if (drive = '0' and (i = h1 or (i = f1 and f_tem(0) = '1')))
           or (drive = '1' and (i = h2 or (i = f2 and f_tem(1) = '1'))) then
          ch <= cod('*');
        end if;
      elsif col = 2 then
        if n >= 30 then ch <= cod('3'); elsif n >= 20 then ch <= cod('2'); elsif n >= 10 then ch <= cod('1'); end if;
      elsif col = 3 then ch <= to_unsigned(48 + (n mod 10), 6);
      elsif col >= 5 and col <= 12 then k := col - 5; fonte_t <= 1;
      elsif col = 13 then ch <= cod('.');
      elsif col >= 14 and col <= 16 then k := col - 6; fonte_t <= 1;
      elsif col >= 18 and col <= 22 then fonte_t <= 2; tcol <= col - 18;
      end if;
    end if;
    m_a <= i & to_unsigned(k, 4);
    if aberto = '1' and x >= X0 and x < X0 + 384 and y >= Y0 and y < Y0 + 160 then dentro <= '1';
    else dentro <= '0';
    end if;
  end process;

  -- Encadeamento: tabela (1 ciclo) -> letra -> fonte (1 ciclo) -> ponto.
  ch2 <= ch_q when fonte_q = 0
         else tq(5 downto 0) when fonte_q = 1
         else letra("FLASH", tcol_q) when tq(7 downto 6) = "11"
         else letra("5,25 ", tcol_q) when tq(7) = '1'
         else letra("HD   ", tcol_q);
  fa <= ch2 & ly_q;
  fonte : entity work.menu_font port map (clk => clk, a => fa, q => fq);

  process (clk)
  begin
    if rising_edge(clk) then
      ch_q <= ch; fonte_q <= fonte_t; tcol_q <= tcol;       -- espera a tabela
      ly_q <= y(2 downto 0) - to_unsigned(Y0 mod 8, 3);
      dentro_q <= dentro; inv_q <= inv;
      fx_q <= resize(shift_right(x - X0, 1), 3);
      dentro_r <= dentro_q; inv_r <= inv_q; fx_r <= fx_q;   -- espera a fonte
    end if;
  end process;

  -- Fora da janela passa o video do Apple; dentro, verde claro sobre verde escuro.
  rgb_out <= rgb_in when dentro_r = '0' or blank = '1'
             else x"0D1" when (fq(to_integer(fx_r)) xor inv_r) = '1'
             else x"021";
end architecture;

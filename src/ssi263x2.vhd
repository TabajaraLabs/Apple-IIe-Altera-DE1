-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- Dois sintetizadores de fala SSI263 com um so motor de calculo - DE1 v1.11
-- Versao em ponto fixo do modelo ssi263-speech (Tamas Geczy, licenca MIT) usado
-- na Mockingboard Pico, com a fonte glotal da propria Mockingboard Pico.
-- Os registradores e o tempo dos fonemas sao exatos em ciclos do barramento;
-- a sintese roda no relogio do filtro (registrador 4) de cada chip.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.ssi263_tab.all;

entity ssi263x2 is
  port (
    clk : in std_logic;                          -- 14,3 MHz
    ce : in std_logic;                           -- uma vez por ciclo do 6502
    reset : in std_logic;                        -- cala os dois chips
    wr : in std_logic_vector(0 to 1);            -- escrita (junto com ce)
    rs : in unsigned(2 downto 0);
    din : in unsigned(7 downto 0);
    ar : out std_logic_vector(0 to 1);           -- pedido de fonema (A/R)
    snd0, snd1 : out signed(15 downto 0);
    amostra : out std_logic_vector(0 to 1));     -- pulso a cada amostra nova
end entity;

architecture rtl of ssi263x2 is
  -- Numeros em ponto fixo.  Q3.24 = 3 bits inteiros e 24 de fracao.
  constant W : integer := 27;                    -- sinais em Q3.24
  subtype sg is signed(W-1 downto 0);
  subtype sl is unsigned(19 downto 0);           -- parametros em Q4.16
  type b8 is array (0 to 1) of unsigned(7 downto 0);
  type b6 is array (0 to 1) of unsigned(5 downto 0);
  type b7 is array (0 to 1) of unsigned(6 downto 0);
  type b2 is array (0 to 1) of unsigned(1 downto 0);
  type b19 is array (0 to 1) of unsigned(18 downto 0);
  type b10 is array (0 to 1) of unsigned(9 downto 0);
  type b17 is array (0 to 1) of unsigned(16 downto 0);
  type b15 is array (0 to 1) of std_logic_vector(14 downto 0);
  type b9 is array (0 to 1) of unsigned(8 downto 0);
  type b5 is array (0 to 1) of unsigned(4 downto 0);
  type b16s is array (0 to 1) of signed(15 downto 0);
  type anelf is array (0 to 12) of sg;
  type anels is array (0 to 10) of sl;
  type anelf2 is array (0 to 1) of anelf;
  type anels2 is array (0 to 1) of anels;

  -- registradores do chip
  -- Registradores: r0 duracao e fonema, r1 inflexao, r2 velocidade e inflexao,
  -- r3 articulacao e amplitude (bit 7 = desligado), r4 relogio do filtro.
  signal r0, r1, r2, r3, r4 : b8 := (others => (others => '0'));
  signal fon : b6 := (others => (others => '0'));
  signal modo : b2 := (others => "00");
  signal modo_ok, fim, onto : std_logic_vector(0 to 1) := "00";
  signal mudo : std_logic_vector(0 to 1) := "11";
  signal kd : b7 := (others => (others => '0'));       -- duracao / 4096 ciclos
  signal tempo : b19 := (others => (others => '0'));
  signal cont : b10 := (others => (others => '0'));
  signal vence : std_logic_vector(0 to 1) := "00";
  signal salta : std_logic_vector(0 to 1) := "11";    -- primeiro tom sem deslizar
  signal ped : std_logic_vector(0 to 1);

  -- estado da sintese
  -- Memoria de cada voz.  af e as_n sao aneis: em vez de escolher o elemento com um
  -- multiplexador grande, tudo gira e o proximo valor aparece sempre na posicao 0.
  signal af : anelf2 := (others => (others => (others => '0')));
  signal as_n : anels2 := (others => (0 to 9 => (others => '0'), 10 => x"10000"));
  signal fase : b17 := (others => (others => '0'));
  signal lfsr : b15 := (others => "000000000000001");
  signal peso_a : b9 := (others => (others => '0'));
  signal gidx : b5 := (others => (others => '1'));
  signal som : b16s := (others => (others => '0'));

  -- motor
  -- Um unico multiplicador (ma x mb -> mp, um relogio depois) faz todas as contas das
  -- duas vozes, em sequencia:
  --   P*   passos deste tick     SLEW   parametros andam ate o alvo do fonema
  --   F*   fase do tom           G*     pulso das cordas vocais
  --   N1   ruido                 S*, V* filtros (formantes)
  --   H*   tira o nivel continuo O*     volume e saida
  type est_t is (PARADO, P1, P2, P3, P4, P5, P6, P7, P8, P9, SLEW, F1P, F2P, F3P, F3Q, DIV,
                 F5P, G1, G2, G3, G4, G5, N1, SA, SB, SC, SD, SE, SF, V1, V2, V3, V4,
                 H1, H2, H3, H4, O1, O2, O3, O4);
  signal est : est_t := PARADO;
  signal c : integer range 0 to 1 := 0;
  signal n : integer range 0 to 15 := 0;
  signal ma : sg := (others => '0');
  signal mb : signed(17 downto 0) := (others => '0');
  signal mp : signed(W+17 downto 0) := (others => '0');
  signal t_c : unsigned(9 downto 0);
  signal s_art, s_f1, s_6, s_amp, s_tr, s_clo : sl;
  signal l_f1, l_f2, l_f3, l_va, l_fa, l_amp : unsigned(3 downto 0);
  signal l_nas : unsigned(1 downto 0);
  signal l_g2, l_g5 : unsigned(16 downto 0);
  signal l_infl : unsigned(11 downto 0);
  signal l_clo : unsigned(16 downto 0);
  signal per : unsigned(16 downto 0);
  signal pulso, segunda : std_logic;
  signal dn, dd : unsigned(17 downto 0);
  signal q : unsigned(7 downto 0);
  signal peso_n : unsigned(8 downto 0);
  signal gsoma : signed(W+17 downto 0);
  signal exc, x, negar, n2, n5, yy : sg;
  signal acc : signed(W+18 downto 0);
  signal secao : integer range 0 to 5;

  -- Arredonda um parametro para o indice das tabelas.
  function arred(v : unsigned(19 downto 0)) return unsigned is   -- Q4.16 -> 0..15
    variable r : unsigned(4 downto 0);
  begin
    r := ('0' & v(19 downto 16)) + ("0000" & v(15));
    if r(4) = '1' then return "1111"; end if;
    return r(3 downto 0);
  end function;
  -- Duracao do fonema em unidades de 4096 ciclos (registradores 0 e 2).
  function duracao(rr0, rr2 : unsigned(7 downto 0); m : unsigned(1 downto 0)) return unsigned is
    variable t : unsigned(4 downto 0);
  begin
    t := "10000" - ('0' & rr2(7 downto 4));
    if m = 1 then return "00" & t; end if;
    case rr0(7 downto 6) is
      when "11" => return "00" & t;
      when "10" => return '0' & t & '0';
      when "01" => return ("00" & t) + ('0' & t & '0');
      when others => return t & "00";
    end case;
  end function;
begin
  -- A/R: o chip avisa que quer o proximo fonema.  Vai para o CA1 da 6522.
  ar <= ped;
  snd0 <= som(0);
  snd1 <= som(1);
  gp : for i in 0 to 1 generate
    ped(i) <= fim(i) and modo_ok(i) and not r3(i)(7) when modo(i) /= 0 else '0';
  end generate;

  -- Lado do Apple: registradores e tempo dos fonemas, um passo por ciclo do 6502.
  regs : process (clk)
    variable carrega : boolean;
    variable d0, d2 : unsigned(7 downto 0);
    variable vm : unsigned(1 downto 0);
  begin
    if rising_edge(clk) then
      if ce = '1' then
        for i in 0 to 1 loop
          carrega := false;
          d0 := r0(i); d2 := r2(i); vm := modo(i);
          if r3(i)(7) = '0' and modo_ok(i) = '1' then
            if tempo(i) /= "1111111111111111111" then tempo(i) <= tempo(i) + 1; end if;
            if tempo(i) + 1 >= kd(i) & x"000" then fim(i) <= '1'; end if;
          end if;
          if wr(i) = '1' then
            case to_integer(rs) is
              when 0 =>
                r0(i) <= din; d0 := din;
                carrega := r3(i)(7) = '0' and modo_ok(i) = '1';
              when 1 =>
                r1(i) <= din;
                carrega := ped(i) = '1';         -- repete o fonema (MB-audit 41:06)
              when 2 => r2(i) <= din;
              when 3 =>
                r3(i) <= din;
                if r3(i)(7) = '1' and din(7) = '0' then
                  modo(i) <= r0(i)(7 downto 6); vm := r0(i)(7 downto 6);
                  modo_ok(i) <= '1';
                  carrega := true;
                end if;
              when others => r4(i) <= din;
            end case;
          end if;
          if carrega then
            fon(i) <= d0(5 downto 0);
            kd(i) <= duracao(d0, d2, vm);
            tempo(i) <= (others => '0');
            fim(i) <= '0';
            onto(i) <= mudo(i);
          end if;
        end loop;
      end if;
      if reset = '1' then
        for i in 0 to 1 loop
          r3(i) <= x"80";
          fim(i) <= '0';
        end loop;
      end if;
    end if;
  end process;

  -- Lado do som: calcula uma amostra de cada voz quando o contador dela vence.
  motor : process (clk)
    variable e : std_logic_vector(26 downto 0);
    variable cur, alvo, passo, novo : sl;
    variable fecha, solta, estoura : boolean;
    variable k : unsigned(18 downto 0);
    variable tt : unsigned(18 downto 0);
    variable s : unsigned(17 downto 0);
    variable wn : sg;
    variable cv : signed(W+18 downto 0);
    variable o : signed(W+17 downto 0);
    variable m : integer range 0 to 3;
    variable b : std_logic;
  begin
    if rising_edge(clk) then
      amostra <= "00";
      mp <= ma * mb;
      for i in 0 to 1 loop
        if ce = '1' then
          if cont(i) = 0 then
            cont(i) <= ("1000000000" - ('0' & r4(i) & '0')) - 1;
            vence(i) <= '1';
          else cont(i) <= cont(i) - 1;
          end if;
        end if;
      end loop;

      -- Dados do fonema atual e o que ele faz com a boca (fecha, solta).
      e := ROM(to_integer(fon(c)));
      fecha := e(2) = '0';
      solta := fecha and e(1) = '1';
      tt := tempo(c);
      k := resize(kd(c), 19);

      case est is
        when PARADO =>
          for i in 0 to 1 loop
            if vence(i) = '1' and (i = 0 or vence(0) = '0') then
              vence(i) <= '0';
              if r3(i)(7) = '0' then c <= i; est <= P1;
              else som(i) <= (others => '0'); amostra(i) <= '1';
              end if;
            end if;
          end loop;
          t_c <= (others => '0');

        -- passos de cada parametro neste tick
        when P1 =>
          t_c <= "1000000000" - ('0' & r4(c) & '0');
          est <= P2;
        when P2 =>
          ma <= signed(resize(t_c, W));
          mb <= to_signed(RECIP(to_integer(r2(c)(7 downto 4))), 18);
          est <= P3;
        when P3 => est <= P4;
        when P4 =>
          ma <= mp(W-1 downto 0);
          mb <= to_signed(ART(to_integer(r3(c)(6 downto 4))), 18);
          est <= P5;
        when P5 =>
          if modo(c) = 1 then m := 0; else m := 3 - to_integer(r0(c)(7 downto 6)); end if;
          mb <= to_signed(AMPS(m), 18);
          est <= P6;
        when P6 =>
          s_art <= resize(unsigned(mp(W+17 downto 18)), 20);
          s_6 <= resize(shift_right(shift_left(unsigned(mp), 2) + shift_left(unsigned(mp), 1), 18), 20);
          s_f1 <= resize(shift_right(shift_left(unsigned(mp), 1) + shift_right(unsigned(mp), 2), 18), 20);
          mb <= to_signed(GLIDE(to_integer(r1(c)(2 downto 0))), 18);
          est <= P7;
        when P7 =>
          s_amp <= resize(unsigned(mp(W+17 downto 18)), 20);
          est <= P8;
        when P8 =>
          s_tr <= resize(unsigned(mp(W+17 downto 20)), 20);
          s_clo <= resize(t_c & "0000", 20) + resize(t_c(9 downto 4), 20);
          n <= 0;
          est <= SLEW;

        -- cada parametro anda ate o alvo do fonema
        when SLEW =>
          cur := as_n(c)(0);
          passo := s_art;
          alvo := (others => '0');
          case n is
            when 0 => alvo(19 downto 16) := unsigned(e(26 downto 23)); passo := s_f1;
            when 1 => alvo(19 downto 16) := unsigned(e(22 downto 19));
            when 2 => alvo(19 downto 16) := unsigned(e(18 downto 15));
            when 3 => alvo(19 downto 16) := unsigned(e(14 downto 11));
            when 4 => alvo(19 downto 16) := unsigned(e(10 downto 7)); passo := s_6;
            when 5 => alvo(19 downto 16) := unsigned(e(6 downto 3)); passo := s_6;
            when 6 | 7 =>
              passo := s_6;
              if e(0) = '1' and n = 6 then alvo(19 downto 16) := unsigned(e(6 downto 3));
              elsif e(0) = '1' then alvo(17 downto 14) := unsigned(e(6 downto 3));
              elsif n = 7 then alvo(19 downto 16) := unsigned(e(6 downto 3));
              end if;
              if fecha and (not solta or tt < shift_left(k, 11) + shift_left(k, 9)
                                               + shift_left(k, 8)) then
                alvo := (others => '0');            -- ruido preso ate a soltura
              elsif solta and tt >= shift_left(k, 11) + shift_left(k, 10) + shift_left(k, 6) then
                alvo := shift_right(alvo, 2) + shift_right(alvo, 4);   -- cauda (0,31)
              end if;
            when 8 => alvo(19 downto 16) := r3(c)(3 downto 0); passo := s_amp;
            when 9 =>
              if modo(c) = 3 then alvo(19 downto 15) := r1(c)(7 downto 3);
              else alvo(19 downto 12) := r1(c);
              end if;
              passo := s_tr;
            when others =>
              passo := s_clo;
              if fecha and (not solta or onto(c) = '1' or tt >= shift_left(k, 10))
                 and not (solta and tt >= shift_left(k, 11) + shift_left(k, 9) + shift_left(k, 8)) then
                alvo := (others => '0');
              elsif not fecha or (solta and tt >= shift_left(k, 11) + shift_left(k, 9) + shift_left(k, 8)) then
                alvo := x"10000";
              else alvo := cur;
              end if;
          end case;
          if n = 9 and (modo(c) /= 3 or salta(c) = '1') then novo := alvo; salta(c) <= '0';
          elsif alvo >= cur then
            if alvo - cur <= passo then novo := alvo; else novo := cur + passo; end if;
          else
            if cur - alvo <= passo then novo := alvo; else novo := cur - passo; end if;
          end if;
          for i in 0 to 9 loop as_n(c)(i) <= as_n(c)(i+1); end loop;
          as_n(c)(10) <= novo;
          case n is
            when 0 => l_f1 <= arred(novo);
            when 1 => l_f2 <= arred(novo);
            when 2 => l_f3 <= arred(novo);
            when 3 => l_nas <= resize(arred(novo), 2);
            when 4 => l_va <= arred(novo);
            when 5 => l_fa <= arred(novo);
            when 6 => l_g2 <= '0' & novo(19 downto 4);
            when 7 => l_g5 <= '0' & novo(19 downto 4);
            when 8 => l_amp <= arred(novo);
                      if novo < x"08000" or (l_va = 0 and l_fa = 0
                         and ('0' & l_g2) + ('0' & l_g5) < 2048) then mudo(c) <= '1';
                      else mudo(c) <= '0'; end if;
            when 9 => l_infl <= ('0' & novo(19 downto 9)) + (r2(c)(3) & "00000000" & r2(c)(2 downto 0));
            when others => l_clo <= novo(16 downto 0);
          end case;
          if n = 10 then est <= F1P; else n <= n + 1; end if;

        -- pulso da voz: periodo = 8 x (4096 - inflexao) ciclos
        when F1P =>
          -- Periodo do tom conforme a inflexao.
          per <= "01000000000000000" - ("00" & l_infl & "000");
          est <= F2P;
        when F2P =>
          s := ('0' & fase(c)) + ("00000000" & t_c);
          pulso <= '0';
          estoura := s >= ('0' & per);
          if estoura then
            s := s - ('0' & per);
            pulso <= '1';
            if s >= "00000000" & t_c then s := (others => '0'); end if;
          end if;
          fase(c) <= s(16 downto 0);
          dn <= s;
          dd <= "00000000" & t_c;
          n <= 7;
          segunda <= '0';
          est <= DIV;
        when DIV =>                               -- 8 bits de dn/dd
          s := dn(16 downto 0) & '0';
          if s >= dd then dn <= s - dd; q <= q(6 downto 0) & '1';
          else dn <= s; q <= q(6 downto 0) & '0';
          end if;
          if n /= 0 then n <= n - 1;
          elsif segunda = '0' then
            est <= F3P;
          else est <= F5P;
          end if;
        when F3P =>
          peso_n <= '0' & q;
          est <= F3Q;
        when F3Q =>                               -- fase em 1/256 de periodo
          dn <= '0' & fase(c);
          dd <= '0' & per;
          segunda <= '1';
          n <= 7;
          est <= DIV;
        when F5P =>
          if pulso = '1' then
            gidx(c) <= (others => '0');
          elsif gidx(c) /= "11111" then
            gidx(c) <= gidx(c) + 1;
          end if;
          est <= G1;
        -- fonte glotal: gw(j)*(1-a) + gw(j-1)*a
        when G1 =>
          if pulso = '1' then peso_a(c) <= "100000000" - peso_n; end if;
          est <= G2;
        when G2 =>
          if gidx(c)(4) = '0' then ma <= to_signed(GLOTE(to_integer(gidx(c)(3 downto 0))), W);
          else ma <= (others => '0'); end if;
          mb <= signed(resize("100000000" - peso_a(c), 18));
          est <= G3;
        when G3 =>
          if gidx(c) /= 0 and gidx(c) <= 15 then
            ma <= to_signed(GLOTE(to_integer(gidx(c)(3 downto 0)) - 1), W);
          else ma <= (others => '0'); end if;
          mb <= signed(resize(peso_a(c), 18));
          est <= G4;
        when G4 => gsoma <= mp; est <= G5;
        when G5 =>
          ma <= resize(gsoma + mp, W);            -- Q24
          mb <= to_signed(to_integer(l_va) * 4369, 18);
          est <= N1;
        when N1 =>
          -- Ruido das consoantes: registrador de deslocamento de 15 bits.
          b := lfsr(c)(14) xor lfsr(c)(13);
          lfsr(c) <= lfsr(c)(13 downto 0) & b;
          if l_va = 0 then x <= to_signed(RUIDO0, W);
          else x <= to_signed(RUIDO(to_integer(q(7 downto 4))), W); end if;
          if b = '0' then negar <= (others => '1'); else negar <= (others => '0'); end if;
          secao <= 0;
          est <= V1;
        when V1 =>
          exc <= resize(shift_right(mp, 16), W);
          x <= (x xor negar);
          est <= SA;

        -- secoes: 0 forma do ruido, 1 a 5 formantes.  w = g.x + a1.w1 - a2.w2
        when SA =>
          ma <= x;
          case secao is
            when 0 => mb <= to_signed(SH_G, 18);
            when 1 => mb <= to_signed(F1_G(to_integer(l_f1)), 18);
            when 2 => mb <= to_signed(F2_G(to_integer(l_nas & l_f2)), 18);
            when 3 => mb <= to_signed(F3_G(to_integer(l_f3)), 18);
            when 4 => mb <= to_signed(F4_G, 18);
            when others => mb <= to_signed(F5_G, 18);
          end case;
          est <= SB;
        when SB =>
          ma <= af(c)(0);
          case secao is
            when 0 => mb <= to_signed(SH_A1, 18);
            when 1 => mb <= to_signed(F1_A1(to_integer(l_f1)), 18);
            when 2 => mb <= to_signed(F2_A1(to_integer(l_nas & l_f2)), 18);
            when 3 => mb <= to_signed(F3_A1(to_integer(l_f3)), 18);
            when 4 => mb <= to_signed(F4_A1, 18);
            when others => mb <= to_signed(F5_A1, 18);
          end case;
          est <= SC;
        when SC =>
          ma <= af(c)(1);
          case secao is
            when 0 => mb <= to_signed(SH_A2, 18);
            when 1 => mb <= to_signed(F1_A2, 18);
            when 2 => mb <= to_signed(F2_A2(to_integer(l_nas)), 18);
            when 3 => mb <= to_signed(F3_A2, 18);
            when 4 => mb <= to_signed(F4_A2, 18);
            when others => mb <= to_signed(F5_A2, 18);
          end case;
          acc <= resize(mp, W+19) + 65536;
          est <= SD;
        when SD => acc <= acc + shift_left(resize(mp, W+19), 1); est <= SE;
        when SE => acc <= acc + mp; est <= SF;
        when SF =>
          cv := shift_right(acc, 17);
          wn := cv(W-1 downto 0);
          if secao = 0 then yy <= wn - af(c)(1);
          else yy <= wn + shift_left(af(c)(0), 1) + af(c)(1); end if;
          -- Fim de uma secao: guarda w1 e w2 e gira o anel para a proxima.
          for i in 0 to 10 loop af(c)(i) <= af(c)(i+2); end loop;
          af(c)(11) <= wn;
          af(c)(12) <= af(c)(0);
          est <= V2;
        when V2 =>
          if secao = 0 then                       -- ruido de F2 e de F5
            ma <= yy; mb <= signed(resize(l_g2, 18));
            est <= V3;
          elsif secao = 5 then est <= H1;
          else
            if secao = 1 then x <= yy + n2;
            elsif secao = 4 then x <= yy + n5;
            else x <= yy; end if;
            secao <= secao + 1;
            est <= SA;
          end if;
        when V3 => mb <= signed(resize(l_g5, 18)); est <= V4;
        when V4 =>
          n2 <= resize(shift_right(mp, 12), W);
          x <= exc;
          secao <= 1;
          est <= P9;
        when P9 => n5 <= resize(shift_right(mp, 12), W); est <= SA;

        -- passa-alta: w = x/4 + r.w1 ; y = 4 (w - w1)
        when H1 => ma <= af(c)(0); mb <= to_signed(HP_R, 18); est <= H2;
        when H2 => est <= H3;
        when H3 =>
          wn := resize(shift_right(mp + 65536, 17), W) + shift_right(yy, 2);
          yy <= shift_left(wn - af(c)(0), 2);
          for i in 0 to 11 loop af(c)(i) <= af(c)(i+1); end loop;
          af(c)(12) <= wn;
          est <= H4;
        -- volume e fechamento da boca
        when H4 => ma <= signed(resize(l_clo, W)); mb <= signed(resize(l_amp, 18)); est <= O1;
        when O1 => est <= O2;
        when O2 => ma <= yy; mb <= resize(shift_right(mp, 4), 18); est <= O3;
        when O3 => est <= O4;
        when O4 =>
          o := shift_right(mp, 22);
          if o > 32767 then som(c) <= to_signed(32767, 16);
          elsif o < -32767 then som(c) <= to_signed(-32767, 16);
          else som(c) <= o(15 downto 0); end if;
          amostra(c) <= '1';
          est <= PARADO;
      end case;
    end if;
  end process;
end architecture;

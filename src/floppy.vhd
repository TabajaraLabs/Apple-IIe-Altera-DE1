-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- floppy - controlador Disk II (slot 6) com 2 drives, imagens .DSK/.DO/.PO - v1.13
-- A trilha atual de cada drive fica em RAM (4 KB, setores sem codificar).  Os
-- "nibbles" 6-e-2 sao feitos na leitura e desfeitos na gravacao, byte a byte.
-- A trilha vem do cartao SD ou da flash quando o programa vai usa-la; nessa hora
-- o processador fica parado (pausa) e o disco tambem "para de girar".
-- A trilha alterada volta ao cartao antes de outra entrar, 1 s depois de o motor
-- desligar, na troca de disco e no reset.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity floppy is
  generic (MOTOR_BITS : integer := 20);          -- motor desliga ~1 s depois
  port (
    clk, rstn : in std_logic;                    -- rstn: so na ligacao
    reset : in std_logic;                        -- reset do Apple
    phase_f, parado : in std_logic;              -- parado: processador em pausa
    a : in unsigned(3 downto 0);
    din : in unsigned(7 downto 0);
    we, dev_sel : in std_logic;
    dout : out unsigned(7 downto 0);
    pausa : out std_logic;
    -- escolha feita na janela; os dados da imagem estao na tabela
    troca, tdrive : in std_logic;
    timg : in unsigned(4 downto 0);
    ejeta : in std_logic;                        -- tira os discos do cartao SD
    tem_disco : out std_logic_vector(1 downto 0);
    t_a : out unsigned(8 downto 0);
    t_q : in unsigned(7 downto 0);
    -- cartao SD, emprestado do slot 7
    sd_livre : in std_logic;
    uso : out std_logic;                         -- cartao, flash e tabela em uso
    sd_cs, sd_go : out std_logic;
    sd_tx : out unsigned(7 downto 0);
    sd_rx : in unsigned(7 downto 0);
    sd_ocup : in std_logic;
    sd_hc : in std_logic;                        -- 1 = enderecos em blocos
    -- flash
    fl_req : out std_logic;
    fl_a : out unsigned(21 downto 0);
    fl_q : in unsigned(7 downto 0);
    fl_ack : in std_logic;
    -- indicadores
    girando : out std_logic;
    leds : out std_logic_vector(3 downto 0);     -- 0 le 1, 1 grava 1, 2 le 2, 3 grava 2
    trilha1, trilha2 : out unsigned(5 downto 0));
end entity;

architecture rtl of floppy is
  -- Formato da trilha que o 6502 enxerga: 16 setores de 392 nibbles cada:
  --   0..15   sincronismo (FF)            16..18  prologo de endereco D5 AA 96
  --   19..26  volume, trilha, setor, soma 27..29  epilogo DE AA EB
  --   30..35  sincronismo                 36..38  prologo de dados D5 AA AD
  --   39..380 342 nibbles de dados 6-e-2  381     soma      382..384 epilogo
  -- Nada disso fica guardado: cada nibble e calculado pela posicao (pos) na hora.
  constant N : integer := 392;                   -- nibbles por setor
  -- Tabela 6-e-2 do DOS 3.3: 6 bits viram um byte valido para o disco.
  type tab_t is array (0 to 63) of unsigned(7 downto 0);
  constant ENC : tab_t := (
    x"96", x"97", x"9A", x"9B", x"9D", x"9E", x"9F", x"A6",
    x"A7", x"AB", x"AC", x"AD", x"AE", x"AF", x"B2", x"B3",
    x"B4", x"B5", x"B6", x"B7", x"B9", x"BA", x"BB", x"BC",
    x"BD", x"BE", x"BF", x"CB", x"CD", x"CE", x"CF", x"D3",
    x"D6", x"D7", x"D9", x"DA", x"DB", x"DC", x"DD", x"DE",
    x"DF", x"E5", x"E6", x"E7", x"E9", x"EA", x"EB", x"EC",
    x"ED", x"EE", x"EF", x"F2", x"F3", x"F4", x"F5", x"F6",
    x"F7", x"F9", x"FA", x"FB", x"FC", x"FD", x"FE", x"FF");

  -- Caminho inverso, usado na gravacao: byte do disco -> 6 bits.
  function dec(b : unsigned(7 downto 0)) return unsigned is
  begin
    case to_integer(b) is
      when 16#96# => return "000000";
      when 16#97# => return "000001";
      when 16#9A# => return "000010";
      when 16#9B# => return "000011";
      when 16#9D# => return "000100";
      when 16#9E# => return "000101";
      when 16#9F# => return "000110";
      when 16#A6# => return "000111";
      when 16#A7# => return "001000";
      when 16#AB# => return "001001";
      when 16#AC# => return "001010";
      when 16#AD# => return "001011";
      when 16#AE# => return "001100";
      when 16#AF# => return "001101";
      when 16#B2# => return "001110";
      when 16#B3# => return "001111";
      when 16#B4# => return "010000";
      when 16#B5# => return "010001";
      when 16#B6# => return "010010";
      when 16#B7# => return "010011";
      when 16#B9# => return "010100";
      when 16#BA# => return "010101";
      when 16#BB# => return "010110";
      when 16#BC# => return "010111";
      when 16#BD# => return "011000";
      when 16#BE# => return "011001";
      when 16#BF# => return "011010";
      when 16#CB# => return "011011";
      when 16#CD# => return "011100";
      when 16#CE# => return "011101";
      when 16#CF# => return "011110";
      when 16#D3# => return "011111";
      when 16#D6# => return "100000";
      when 16#D7# => return "100001";
      when 16#D9# => return "100010";
      when 16#DA# => return "100011";
      when 16#DB# => return "100100";
      when 16#DC# => return "100101";
      when 16#DD# => return "100110";
      when 16#DE# => return "100111";
      when 16#DF# => return "101000";
      when 16#E5# => return "101001";
      when 16#E6# => return "101010";
      when 16#E7# => return "101011";
      when 16#E9# => return "101100";
      when 16#EA# => return "101101";
      when 16#EB# => return "101110";
      when 16#EC# => return "101111";
      when 16#ED# => return "110000";
      when 16#EE# => return "110001";
      when 16#EF# => return "110010";
      when 16#F2# => return "110011";
      when 16#F3# => return "110100";
      when 16#F4# => return "110101";
      when 16#F5# => return "110110";
      when 16#F6# => return "110111";
      when 16#F7# => return "111000";
      when 16#F9# => return "111001";
      when 16#FA# => return "111010";
      when 16#FB# => return "111011";
      when 16#FC# => return "111100";
      when 16#FD# => return "111101";
      when 16#FE# => return "111110";
      when 16#FF# => return "111111";
      when others => return "000000";
    end case;
  end function;

  -- setor fisico -> setor na imagem
  function setor(p : unsigned(3 downto 0); po : std_logic) return unsigned is
    variable r : unsigned(3 downto 0);
  begin
    if p = 0 or p = 15 then r := p;
    elsif po = '1' then r := p(0) & p(3 downto 1);         -- ProDOS: p*8 mod 15
    else r := not (p(0) & p(3 downto 1));                  -- DOS: p*7 mod 15
    end if;
    return r;
  end function;

  -- Estado de cada drive (indice 0 = drive 1, 1 = drive 2):
  --   meia   posicao da cabeca em meias trilhas     tbuf   trilha que esta na RAM
  --   valida a RAM tem mesmo a trilha tbuf          suja   blocos alterados, a gravar
  --   lba    inicio da imagem no cartao (blocos) ou parte da flash
  type mt_t is array (0 to 1) of unsigned(6 downto 0);
  signal meia : mt_t := (others => (others => '0'));       -- meia trilha 0..79
  type tr_t is array (0 to 1) of unsigned(5 downto 0);
  signal tcab : tr_t;
  signal tbuf : tr_t := (others => (others => '0'));
  type lba_t is array (0 to 1) of unsigned(31 downto 0);
  signal lba : lba_t := (others => (others => '0'));
  type b8_t is array (0 to 1) of std_logic_vector(7 downto 0);
  signal suja : b8_t := (others => (others => '0'));       -- 1 bit por 512 bytes
  signal tem, flash, po, wp, valida : std_logic_vector(1 downto 0) := "00";

  signal fases : std_logic_vector(3 downto 0) := "0000";
  signal motor, gira, sel, q6, q7 : std_logic := '0';
  signal mcnt : unsigned(MOTOR_BITS - 1 downto 0) := (others => '0');
  signal d : natural range 0 to 1;
  signal boa, falta, precisa : std_logic := '0';

  signal tic : unsigned(4 downto 0) := (others => '0');
  signal sect, arq : unsigned(3 downto 0) := (others => '0');
  signal pos : natural range 0 to N - 1 := 0;
  signal dreg, wreg, prox : unsigned(7 downto 0) := x"00";
  signal ant6, twos : unsigned(5 downto 0) := (others => '0');
  signal ep : natural range 0 to 8 := 0;                   -- passos da leitura
  -- gravacao
  signal h1, h2, s5 : unsigned(7 downto 0) := x"00";
  signal acnt : natural range 0 to 8 := 0;
  signal dcnt : natural range 0 to 343 := 343;
  signal gp : natural range 0 to 9 := 0;
  signal idx : natural range 0 to 343 := 0;
  signal marca : std_logic := '0';
  signal marca_d : natural range 0 to 1 := 0;
  signal marca_b : natural range 0 to 7 := 0;

  signal m_a : std_logic_vector(12 downto 0);
  signal m_d, m_qs : std_logic_vector(7 downto 0);
  signal m_q : unsigned(7 downto 0);
  signal m_we : std_logic;
  signal n_b, n_d : unsigned(7 downto 0) := x"00";         -- pelo lado do disco
  signal n_we : std_logic := '0';

  -- Maquina de estados que move trilhas entre RAM, cartao e flash:
  --   PEGA/DECIDE   para o Apple e escolhe a tarefa (gravar, ejetar, trocar, ler)
  --   TAB*          le as opcoes da imagem na tabela      F_*   le a trilha da flash
  --   PROX_B..FIMB2 um bloco do cartao (CMD17 le, CMD24 grava)
  --   ERRO*         esvazia uma leitura cortada e tenta ate 3 vezes
  --   SPI*          sub-rotina: troca um byte e segue no estado 'volta'
  type st_t is (OCIOSO, PEGA, DECIDE, TAB1, TAB2, TAB3, F_REQ, F_ACK, F_MAIS,
                PROX_B, CMD0, CMD1, ARG4, CRC1, R1A, R1B, TOKA, TOKB, RDA, RDB, RDC, CRC2,
                WFE, WMEM, WMEM2, WD, WD2, WCRC, WRESP, WRESP2, BUSYA, BUSYB, FIMB, FIMB2,
                ERRO, DRENA, ERRO2, SPI1, SPI2, SPI3);
  signal st, volta : st_t := OCIOSO;
  signal c : natural range 0 to 1 := 0;                    -- drive em transferencia
  signal c_v : std_logic_vector(0 downto 0);
  signal gravando, prec, meu : std_logic := '0';
  signal pend_t, pend_e, pend_d : std_logic := '0';
  signal pend_i : unsigned(4 downto 0) := (others => '0');
  signal n12 : unsigned(11 downto 0) := (others => '0');
  signal k : natural range 0 to 31 := 0;
  signal espera : unsigned(18 downto 0) := (others => '0');
  signal tent : natural range 0 to 3 := 0;
  signal x_we : std_logic := '0';
  signal x_d : unsigned(7 downto 0) := x"FF";
  signal bl, arg : unsigned(31 downto 0);
begin
  -- d = drive escolhido.  boa: a RAM tem a trilha sob a cabeca.  falta: precisa busca-la.
  d <= 1 when sel = '1' else 0;
  tcab(0) <= meia(0)(6 downto 1);
  tcab(1) <= meia(1)(6 downto 1);
  trilha1 <= tcab(0);
  trilha2 <= tcab(1);
  girando <= gira;
  tem_disco <= tem;
  boa <= '1' when tem(d) = '1' and valida(d) = '1' and tbuf(d) = tcab(d) else '0';
  falta <= '1' when tem(d) = '1' and boa = '0' and tcab(d) < 35 else '0';
  leds(0) <= gira and tem(0) and not sel and not q7;
  leds(1) <= gira and tem(0) and not sel and q7;
  leds(2) <= gira and tem(1) and sel and not q7;
  leds(3) <= gira and tem(1) and sel and q7;

  -- registradores $C0E0-$C0EF: fases, motor, drive, Q6 e Q7 -----------------
  process (clk)
    variable f : std_logic_vector(3 downto 0);
    variable h : unsigned(6 downto 0);
    variable mais, menos : std_logic;
    variable im, in1 : unsigned(1 downto 0);
  begin
    if rising_edge(clk) then
      precisa <= '0';
      if reset = '1' then
        fases <= "0000"; motor <= '0'; sel <= '0'; q6 <= '0'; q7 <= '0';
        gira <= '0'; mcnt <= (others => '0');
      elsif phase_f = '1' and parado = '0' then
        -- O motor continua girando ~1 s depois de desligado, como no drive real
        -- (o RWTS conta com isso entre um setor e outro).
        if motor = '1' then mcnt <= (others => '1');
        elsif mcnt /= 0 then mcnt <= mcnt - 1;
        end if;
        if motor = '1' or mcnt /= 0 then gira <= '1'; else gira <= '0'; end if;
        if dev_sel = '1' then
          case a(3 downto 1) is
            when "100" => motor <= a(0);
            when "101" => sel <= a(0);
            when "110" => q6 <= a(0);
            when "111" => q7 <= a(0);
            when others =>
              -- Motor de passo: a cabeca anda meia trilha quando a fase vizinha esta
              -- ligada e a do outro lado nao.  E assim que o DOS move o braco.
              f := fases;
              f(to_integer(a(2 downto 1))) := a(0);
              fases <= f;
              h := meia(d);
              im := h(1 downto 0) + 1;
              in1 := h(1 downto 0) - 1;
              mais := f(to_integer(im));
              menos := f(to_integer(in1));
              if gira = '1' and mais = '1' and menos = '0' and h /= 79 then meia(d) <= h + 1;
              elsif gira = '1' and menos = '1' and mais = '0' and h /= 0 then meia(d) <= h - 1;
              end if;
          end case;
          if a(3 downto 2) = "11" then precisa <= motor or gira; end if;
        end if;
      end if;
    end if;
  end process;
  -- Com Q6=1 e Q7=0 o bit 7 devolve a protecao contra gravacao; no resto, o dado.
  dout <= wp(d) & "0000000" when q6 = '1' and q7 = '0' else dreg;

  -- lado do disco: nibbles --------------------------------------------------
  arq <= setor(sect, po(d));
  process (clk)
    variable t : unsigned(5 downto 0);
    variable nib, avanca : std_logic;
    variable v : unsigned(7 downto 0);
  begin
    if rising_edge(clk) then
      n_we <= '0';
      marca <= '0';
      avanca := '0';
      nib := '0';
      if phase_f = '1' and parado = '0' then
        if dev_sel = '1' and we = '1' and a(3 downto 2) = "11" and a(0) = '1' then wreg <= din; end if;
        if dev_sel = '1' and a = x"C" then
          -- Leitura de $C0EC: em modo de gravacao cada acesso grava um nibble.
          if q7 = '1' then nib := '1'; else dreg <= x"00"; end if;
        end if;
        -- Um nibble novo a cada 32 ciclos do Apple (4 us por bit).  Quem le $C0EC
        -- espera o bit 7 subir; depois de lido, o registrador zera ate o proximo.
        tic <= tic + 1;
        if tic = 31 and gira = '1' and q7 = '0' and boa = '1' then
          dreg <= prox;
          avanca := '1';
        end if;
      end if;

      -- leitura: prepara o proximo nibble
      if avanca = '1' then
        if pos = N - 1 then pos <= 0; sect <= sect + 1; else pos <= pos + 1; end if;
      end if;
      if q7 = '1' or avanca = '1' then ep <= 1;
      else
        -- Prepara com antecedencia o nibble da posicao pos.  Os 86 primeiros de dados
        -- juntam os 2 bits baixos de tres bytes; os 256 seguintes trazem os 6 altos.
        -- Cada um sai com XOR do anterior (ant6), que e a soma de verificacao.
        case ep is
          when 0 => null;
          when 1 =>
            ep <= 0;
            prox <= x"FF";
            if pos >= 19 and pos <= 26 then                -- endereco em 4-e-4
              case (pos - 19)/2 is
                when 0 => v := x"FE";                      -- volume 254
                when 1 => v := "00" & tcab(d);
                when 2 => v := "0000" & sect;
                when others => v := x"FE" xor ("00" & tcab(d)) xor ("0000" & sect);
              end case;
              if (pos mod 2) = 1 then v := '0' & v(7 downto 1); end if;
              prox <= v or x"AA";
            elsif pos >= 39 and pos < 381 then
              if pos < 125 then n_b <= to_unsigned(pos - 39, 8);
              else n_b <= to_unsigned(pos - 125, 8); end if;
              ep <= 2;
            else
              case pos is
                when 16 | 36 => prox <= x"D5"; ant6 <= "000000";
                when 17 | 28 | 37 | 383 => prox <= x"AA";
                when 18 => prox <= x"96";
                when 27 | 382 => prox <= x"DE";
                when 29 | 384 => prox <= x"EB";
                when 38 => prox <= x"AD";
                when 381 => prox <= ENC(to_integer(ant6));
                when others => null;
              end case;
            end if;
          when 2 | 4 | 6 => ep <= ep + 1;                  -- espera a RAM
          when 3 =>
            if pos >= 125 then
              t := m_q(7 downto 2);
              prox <= ENC(to_integer(t xor ant6));
              ant6 <= t;
              ep <= 0;
            else
              twos <= "0000" & m_q(0) & m_q(1);
              n_b <= n_b + 86;
              ep <= 4;
            end if;
          when 5 =>
            twos(3 downto 2) <= m_q(0) & m_q(1);
            n_b <= n_b + 86;
            if pos < 123 then ep <= 6; else ep <= 8; end if;
          when 7 =>
            twos(5 downto 4) <= m_q(0) & m_q(1);
            ep <= 8;
          when others =>
            prox <= ENC(to_integer(twos xor ant6));
            ant6 <= twos;
            ep <= 0;
        end case;
      end if;

      -- gravacao: um nibble a cada acesso a $C0EC com Q7 ligado
      if nib = '1' and boa = '1' and wp(d) = '0' then
        tic <= (others => '0');
        if pos /= N - 1 then pos <= pos + 1; end if;
        h2 <= h1;
        h1 <= wreg;
        -- Procura os prologos no fluxo que o programa grava.  D5 AA 96: o endereco diz
        -- em que setor estamos (formatacao).  D5 AA AD: comecam 342 nibbles de dados.
        if h2 = x"D5" and h1 = x"AA" and wreg = x"96" then acnt <= 8; dcnt <= 343;
        elsif h2 = x"D5" and h1 = x"AA" and wreg = x"AD" then acnt <= 0; dcnt <= 0; ant6 <= "000000";
        else
          if acnt /= 0 then
            acnt <= acnt - 1;
            if acnt = 4 then s5 <= wreg; end if;
            if acnt = 3 then
              v := (s5(6 downto 0) & '1') and wreg;
              sect <= v(3 downto 0);
            end if;
            if acnt = 1 then pos <= 27; end if;
          end if;
          if dcnt /= 343 then
            dcnt <= dcnt + 1;
            t := dec(wreg) xor ant6;
            ant6 <= t;
            twos <= t;
            idx <= dcnt;
            if dcnt < 342 then gp <= 1; end if;
            if dcnt = 341 then
              -- Setor completo: marca o bloco de 512 bytes como alterado.
              marca <= '1'; marca_d <= d; marca_b <= to_integer(arq(3 downto 1));
            end if;
          end if;
        end if;
      end if;
      -- desfaz o 6-e-2 na RAM: le, junta, escreve
      -- Desmonta o 6-e-2: como os bits de um byte chegam em nibbles diferentes,
      -- cada nibble gravado exige ler, juntar e regravar de 1 a 3 bytes da RAM.
      case gp is
        when 1 =>
          if idx < 86 then n_b <= to_unsigned(idx, 8); else n_b <= to_unsigned(idx - 86, 8); end if;
          gp <= 2;
        when 2 => gp <= 3;
        when 3 =>
          n_we <= '1';
          if idx < 86 then n_d <= m_q(7 downto 2) & twos(0) & twos(1); gp <= 4;
          else n_d <= twos & m_q(1 downto 0); gp <= 0; end if;
        when 4 => n_b <= n_b + 86; gp <= 5;
        when 5 => gp <= 6;
        when 6 =>
          n_we <= '1';
          n_d <= m_q(7 downto 2) & twos(2) & twos(3);
          if idx < 84 then gp <= 7; else gp <= 0; end if;
        when 7 => n_b <= n_b + 86; gp <= 8;
        when 8 => gp <= 9;
        when 9 => n_we <= '1'; n_d <= m_q(7 downto 2) & twos(4) & twos(5); gp <= 0;
        when others => null;
      end case;
    end if;
  end process;

  -- RAM das duas trilhas ----------------------------------------------------
  -- A RAM guarda 2 trilhas de 4 KB.  O lado do disco usa drive & setor & byte;
  -- a transferencia (meu = 1) usa drive & contador.
  c_v <= "1" when c = 1 else "0";
  m_a <= c_v & std_logic_vector(n12) when meu = '1' else sel & std_logic_vector(arq) & std_logic_vector(n_b);
  m_d <= std_logic_vector(x_d) when meu = '1' else std_logic_vector(n_d);
  m_we <= x_we when meu = '1' else n_we;
  ram : entity work.spram generic map (13, 8, "")
    port map (address => m_a, clock => clk, data => m_d, wren => m_we, q => m_qs);
  m_q <= unsigned(m_qs);

  -- transferencia das trilhas ------------------------------------------------
  uso <= meu;
  -- O Apple so para durante a transferencia, e nunca no meio de um acesso.
  pausa <= '1' when meu = '1' or (st = PEGA and sd_livre = '1') else '0';
  t_a <= pend_i & to_unsigned(11 + k, 4) when k < 5 else pend_i & "1111";
  fl_a <= lba(c)(3 downto 0) & tbuf(c) & n12;
  -- Endereco no cartao: 8 blocos por trilha.  Cartoes antigos querem bytes, nao blocos.
  bl <= lba(c) + (tbuf(c) & n12(11 downto 9));
  arg <= bl when sd_hc = '1' else bl(22 downto 0) & "000000000";

  process (clk)
    -- Atalho para 'mande este byte e depois va para o estado r'.
    procedure spi(b : unsigned(7 downto 0); r : st_t) is
    begin
      sd_tx <= b; volta <= r; st <= SPI1;
    end procedure;
  begin
    if rising_edge(clk) then
      sd_go <= '0';
      fl_req <= '0';
      x_we <= '0';
      if marca = '1' then suja(marca_d)(marca_b) <= '1'; end if;
      if troca = '1' then pend_t <= '1'; pend_d <= tdrive; pend_i <= timg; end if;
      if ejeta = '1' then pend_e <= '1'; end if;
      if precisa = '1' and falta = '1' then prec <= '1'; end if;

      case st is
        when OCIOSO =>
          meu <= '0';
          sd_cs <= '0';
          k <= 31;
          if pend_t = '1' or pend_e = '1' or prec = '1'
             or (gira = '0' and (suja(0) /= x"00" or suja(1) /= x"00")) then
            st <= PEGA;
          end if;
        when PEGA =>                              -- espera a CPU parar e o cartao soltar
          if parado = '0' or sd_livre = '0' then k <= 31;
          elsif k /= 0 then k <= k - 1;
          else meu <= '1'; st <= DECIDE;
          end if;

        when DECIDE =>
          n12 <= (others => '0');
          tent <= 0;
          k <= 0;
          gravando <= '0';
          -- Ordem de prioridade: primeiro salvar o que mudou, so depois trocar ou ler.
          if suja(0) /= x"00" then c <= 0; gravando <= '1'; st <= PROX_B;
          elsif suja(1) /= x"00" then c <= 1; gravando <= '1'; st <= PROX_B;
          elsif pend_e = '1' then
            pend_e <= '0';
            tem <= tem and flash;
            wp <= wp and flash;
          elsif pend_t = '1' then
            if pend_d = '1' then c <= 1; else c <= 0; end if;
            st <= TAB1;
          elsif prec = '1' and falta = '1' then
            c <= d;
            tbuf(d) <= tcab(d);
            valida(d) <= '0';
            if flash(d) = '1' then st <= F_REQ; else st <= PROX_B; end if;
          else
            prec <= '0';
            st <= OCIOSO;
          end if;

        -- dados da imagem escolhida: opcoes e inicio
        when TAB1 => st <= TAB2;
        when TAB2 => st <= TAB3;
        when TAB3 =>
          case k is
            when 0 =>
              tem(c) <= t_q(7); flash(c) <= t_q(6); po(c) <= t_q(5); wp(c) <= t_q(4);
              valida(c) <= '0';
            when 1 => lba(c)(7 downto 0) <= t_q;
            when 2 => lba(c)(15 downto 8) <= t_q;
            when 3 => lba(c)(23 downto 16) <= t_q;
            when others => lba(c)(31 downto 24) <= t_q;
          end case;
          if k = 4 then pend_t <= '0'; st <= DECIDE; else k <= k + 1; st <= TAB1; end if;

        -- trilha da flash
        when F_REQ => fl_req <= '1'; st <= F_ACK;
        when F_ACK =>
          if fl_ack = '1' then x_d <= fl_q; x_we <= '1'; st <= F_MAIS; end if;
        when F_MAIS =>
          n12 <= n12 + 1;
          if n12 = x"FFF" then valida(c) <= '1'; prec <= '0'; st <= DECIDE; else st <= F_REQ; end if;

        -- cartao SD: um bloco de 512 bytes por vez
        when PROX_B =>
          -- Na gravacao, pula os blocos que nao mudaram.
          if gravando = '1' and suja(c)(to_integer(n12(11 downto 9))) = '0' then
            if n12(11 downto 9) = 7 then st <= DECIDE; else n12 <= n12 + 512; end if;
          else
            sd_cs <= '1';
            spi(x"FF", CMD0);
          end if;
        when CMD0 =>
          k <= 3;
          if gravando = '1' then spi(x"58", CMD1); else spi(x"51", CMD1); end if;
        when CMD1 =>
          case k is
            when 3 => spi(arg(31 downto 24), ARG4);
            when 2 => spi(arg(23 downto 16), ARG4);
            when 1 => spi(arg(15 downto 8), ARG4);
            when others => spi(arg(7 downto 0), CRC1);
          end case;
        when ARG4 => k <= k - 1; st <= CMD1;
        when CRC1 => k <= 20; spi(x"01", R1A);
        when R1A => spi(x"FF", R1B);
        when R1B =>
          espera <= (others => '0');
          if sd_rx = x"00" then
            if gravando = '1' then spi(x"FF", WFE); else st <= TOKA; end if;
          elsif sd_rx(7) = '0' or k = 0 then st <= ERRO;
          else k <= k - 1; st <= R1A;
          end if;
        -- leitura
        when TOKA => spi(x"FF", TOKB);
        when TOKB =>
          espera <= espera + 1;
          if sd_rx = x"FE" then st <= RDA;
          elsif sd_rx /= x"FF" or espera(17) = '1' then st <= ERRO;
          else st <= TOKA;
          end if;
        when RDA => spi(x"FF", RDB);
        when RDB => x_d <= sd_rx; x_we <= '1'; st <= RDC;
        when RDC =>
          if n12(8 downto 0) = 511 then spi(x"FF", CRC2);
          else n12 <= n12 + 1; st <= RDA;
          end if;
        when CRC2 => spi(x"FF", FIMB);
        -- gravacao
        when WFE => spi(x"FE", WMEM);
        when WMEM => st <= WMEM2;
        when WMEM2 => st <= WD;
        when WD => spi(m_q, WD2);
        when WD2 =>
          if n12(8 downto 0) = 511 then spi(x"FF", WCRC);
          else n12 <= n12 + 1; st <= WMEM;
          end if;
        when WCRC => spi(x"FF", WRESP);
        when WRESP => spi(x"FF", WRESP2);
        when WRESP2 =>
          -- Resposta 00101 = dados aceitos; em seguida o cartao fica ocupado gravando.
          if sd_rx(4 downto 0) = "00101" then st <= BUSYA; else st <= ERRO; end if;
        when BUSYA => spi(x"FF", BUSYB);
        when BUSYB =>
          espera <= espera + 1;
          if sd_rx = x"FF" then suja(c)(to_integer(n12(11 downto 9))) <= '0'; st <= FIMB;
          elsif espera(18) = '1' then st <= ERRO;
          else st <= BUSYA;
          end if;
        when FIMB => sd_cs <= '0'; tent <= 0; spi(x"FF", FIMB2);
        when FIMB2 =>
          if n12(11 downto 9) = 7 then
            if gravando = '0' then valida(c) <= '1'; prec <= '0'; end if;
            st <= DECIDE;
          else
            n12 <= n12 + 1;
            st <= PROX_B;
          end if;
        when ERRO => espera <= (others => '0'); st <= DRENA;
        when DRENA =>                             -- escoa uma leitura cortada pelo meio
          espera <= espera + 1;
          if espera(9 downto 0) = 600 then sd_cs <= '0'; spi(x"FF", ERRO2); else spi(x"FF", DRENA); end if;
        when ERRO2 =>                             -- 3 tentativas
          n12(8 downto 0) <= (others => '0');
          if tent /= 3 then tent <= tent + 1; st <= PROX_B;
          else
            prec <= '0';
            if gravando = '1' then suja(c) <= x"00"; tem(c) <= '0'; end if;
            st <= DECIDE;
          end if;

        when SPI1 => sd_go <= '1'; st <= SPI2;
        when SPI2 => st <= SPI3;
        when SPI3 => if sd_ocup = '0' then st <= volta; end if;
      end case;

      if rstn = '0' then
        st <= OCIOSO; meu <= '0'; tem <= "00"; valida <= "00"; suja <= (others => x"00");
        pend_t <= '0'; pend_e <= '0'; prec <= '0';
      end if;
    end if;
  end process;
end architecture;

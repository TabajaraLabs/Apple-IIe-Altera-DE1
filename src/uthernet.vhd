-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- uthernet - Uthernet II (W5100 em modo indireto) para o slot 3 - DE1 v1.16
-- O Apple ve 4 registradores, em $C0B4-$C0B7: modo, endereco alto, baixo e dado.
-- A memoria do W5100 ($0000-$7FFF) fica na sobra de 64 KB da SDRAM.  Quem faz a
-- rede e um ESP8266, mestre SPI, no conector GPIO_0.  Os contadores que o Apple
-- le em sequencia (RX_RSR e TX_FSR) sao calculados aqui, na hora, como na
-- MasterEMU: um valor atrasado faria o Apple ler dados que ainda nao chegaram.
--
-- SPI (modo 0, ate 2,5 MHz): 02 = grava, 03 = le (um byte de espera); endereco
-- alto, baixo; dados, com o endereco avancando.
--   0000-7FFF  memoria do W5100
--   8000  R: 7 parado, 4 houve reset, 3..0 comando no socket  W: 1 apaga o bit
--   8001  R: A5   8002  R: modo
--   8004+k  W: liga bits em Sn_IR        8008+k  W: zera os ponteiros e Sn_IR
--   8020+8k: 0/1 rx_wr  2/3 tx_rd (W)    4/5 tx_alvo  6/7 rd_ack (R)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uthernet is
  port (
    clk, rstn, reset : in std_logic;
    phase_f : in std_logic;
    a : in unsigned(3 downto 0);
    din : in unsigned(7 downto 0);
    we, dev_sel : in std_logic;
    dout : out unsigned(7 downto 0);
    pausa : out std_logic;
    -- memoria, no ciclo do Apple
    m_req, m_we : out std_logic;
    m_a : out unsigned(14 downto 0);
    m_q : in unsigned(7 downto 0);
    -- memoria, para o ESP
    b_req, b_we : out std_logic;
    b_a : out unsigned(14 downto 0);
    b_d : out unsigned(7 downto 0);
    b_q : in unsigned(7 downto 0);
    b_ack : in std_logic;
    -- ESP8266
    sck, cs_n, mosi : in std_logic;
    miso, aviso : out std_logic);
end entity;

architecture rtl of uthernet is
  type p_t is array (0 to 3) of unsigned(15 downto 0);
  type i_t is array (0 to 3) of unsigned(4 downto 0);
  -- Ponteiros por socket (0 a 3):
  --   rx_wr   ate onde o ESP ja escreveu      rx_rd   ate onde o Apple diz que leu
  --   rd_ack  rx_rd confirmado pelo comando RECV
  --   tx_wr   ate onde o Apple escreveu       tx_alvo tx_wr confirmado pelo SEND
  --   tx_rd   ate onde o ESP ja transmitiu
  signal rx_wr, tx_rd, rd_ack, tx_alvo, rx_rd, tx_wr : p_t := (others => (others => '0'));
  -- ir: bits de Sn_IR.  pend: socket com comando esperando o ESP.  ev: houve reset.
  signal ir : i_t := (others => (others => '0'));
  signal pend : unsigned(3 downto 0) := "0000";
  signal ev, usado, rst_d : std_logic := '0';
  signal modo : unsigned(7 downto 0) := x"00";
  signal e : unsigned(14 downto 0) := (others => '0');
  signal tmsr : unsigned(7 downto 0) := x"55";
  signal meu, dado, sock, limpa : std_logic := '0';
  signal k : natural range 0 to 3;
  signal r : unsigned(7 downto 0);
  signal rsr, fsr, tam : unsigned(15 downto 0);
  signal lc : unsigned(8 downto 0) := (others => '0');       -- limpeza: 5 blocos de 48
  signal lreq : std_logic := '0';
  signal la : unsigned(14 downto 0);
  signal ld : unsigned(7 downto 0);
  -- SPI
  signal s_ck, s_cs : std_logic_vector(2 downto 0) := "111";
  signal s_di : std_logic_vector(1 downto 0) := "00";
  signal nb : unsigned(2 downto 0) := "000";
  signal si, so, cmd, rq, alto, snap : unsigned(7 downto 0) := x"00";
  signal fase : natural range 0 to 4 := 0;                    -- cmd, alto, baixo, espera, dados
  signal sa : unsigned(15 downto 0) := (others => '0');
  signal sreq, swe, cheio : std_logic := '0';
  signal sd : unsigned(7 downto 0) := x"00";
begin
  -- Decodificacao: $C0B4-$C0B7.  sock: o endereco indireto caiu nos registradores
  -- de um socket ($0400-$07FF); k e o socket e r o registrador dentro dele.
  meu <= '1' when dev_sel = '1' and a(3 downto 2) = "01" else '0';
  dado <= '1' when meu = '1' and a(1 downto 0) = "11" else '0';
  sock <= '1' when e(14 downto 10) = "00001" else '0';
  k <= to_integer(e(9 downto 8));
  r <= e(7 downto 0);
  -- Tamanhos calculados na hora, em aritmetica de 16 bits que da a volta:
  --   rsr = bytes recebidos e ainda nao lidos    fsr = espaco livre para transmitir
  tam <= shift_left(to_unsigned(1024, 16), to_integer(shift_right(tmsr, 2 * k) and x"03"));
  rsr <= rx_wr(k) - rd_ack(k);
  fsr <= tam - (tx_alvo(k) - tx_rd(k));

  -- CR com RECV, IR e SR nao vao para a memoria
  m_req <= dado;
  m_we <= '0' when we = '0' or (sock = '1' and (r = 2 or r = 3 or (r = 1 and din = x"40"))) else '1';
  m_a <= e;

  process (a, modo, e, m_q, sock, r, rsr, fsr, ir, k) begin
    -- Leitura pelo Apple.  Quase tudo vem da memoria; os registradores que mudam
    -- sozinhos (IR, TX_FSR, RX_RSR) sao trocados pelo valor calculado.
    case a(1 downto 0) is
      when "00" => dout <= modo;
      when "01" => dout <= '0' & e(14 downto 8);
      when "10" => dout <= e(7 downto 0);
      when others =>
        dout <= m_q;
        if sock = '1' then
          case to_integer(r) is
            when 16#02# => dout <= "000" & ir(k);
            when 16#20# => dout <= fsr(15 downto 8);
            when 16#21# => dout <= fsr(7 downto 0);
            when 16#26# => dout <= rsr(15 downto 8);
            when 16#27# => dout <= rsr(7 downto 0);
            when others => null;
          end case;
        elsif e = 16#15# then
          dout <= x"00";
          for i in 0 to 3 loop if ir(i) /= 0 then dout(i) <= '1'; end if; end loop;
        end if;
    end case;
  end process;

  -- limpeza no reset do W5100: 240 escritas, com o Apple parado
  la <= "000000000" & lc(5 downto 0) when lc(8 downto 6) = 0
        else "00001" & (lc(7 downto 6) - 1) & "00" & lc(5 downto 0);
  process (lc) begin
    ld <= x"00";
    if lc(8 downto 6) = 0 then
      case to_integer(lc(5 downto 0)) is
        when 16#17# => ld <= x"07";                 -- RTR = 2000
        when 16#18# => ld <= x"D0";
        when 16#19# => ld <= x"08";                 -- RCR
        when 16#1A# | 16#1B# => ld <= x"55";        -- 2 KB por socket
        when others => null;
      end case;
    end if;
  end process;
  pausa <= limpa;
  b_req <= lreq when limpa = '1' else sreq;
  b_we <= '1' when limpa = '1' else swe;
  b_a <= la when limpa = '1' else sa(14 downto 0);
  b_d <= ld when limpa = '1' else sd;
  aviso <= '1' when pend /= 0 or ev = '1' else '0';
  miso <= so(7);

  process (clk)
    variable byte : unsigned(7 downto 0);
    variable tem, zera : std_logic;
    variable j : natural range 0 to 3;
    variable pr : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      lreq <= '0';
      sreq <= '0';
      zera := '0';

      -- ESP8266 --------------------------------------------------------------
      -- SPI escravo por amostragem: os sinais do ESP passam por 3 registros e a
      -- subida do relogio e detectada ja no dominio de 14 MHz (limite ~2,5 MHz).
      s_ck <= s_ck(1 downto 0) & sck;
      s_cs <= s_cs(1 downto 0) & cs_n;
      s_di <= s_di(0) & mosi;
      tem := '0';
      byte := si(6 downto 0) & s_di(1);
      if s_cs(2) = '1' then
        nb <= "000"; fase <= 0; so <= x"FF";
      elsif s_ck(2) = '0' and s_ck(1) = '1' then
        si <= byte;
        so <= so(6 downto 0) & '1';
        nb <= nb + 1;
        if nb = 7 then tem := '1'; end if;
      end if;
      if b_ack = '1' and limpa = '0' then rq <= b_q; end if;
      -- Um byte completo chegou.  fase diz o que ele significa no protocolo.
      if tem = '1' then
        case fase is
          when 0 => cmd <= byte; fase <= 1;
          when 1 => sa(15 downto 8) <= byte; fase <= 2;
          when 2 =>
            sa(7 downto 0) <= byte;
            swe <= '0';
            if cmd = x"03" then fase <= 3; else fase <= 4; end if;
          when others =>
            fase <= 4;
            j := to_integer(sa(4 downto 3));
            if cmd = x"02" then
              if sa(15) = '0' then
                sd <= byte; swe <= '1'; sreq <= '1';     -- endereco avanca no fim
              else
                case to_integer(sa(5 downto 0)) is
                  when 0 =>
                    pend <= pend and not byte(3 downto 0);
                    if byte(4) = '1' then ev <= '0'; end if;
                  when 4 to 7 => ir(to_integer(sa(1 downto 0))) <= ir(to_integer(sa(1 downto 0))) or byte(4 downto 0);
                  when 8 to 11 =>
                    j := to_integer(sa(1 downto 0));
                    rx_wr(j) <= x"0000"; tx_rd(j) <= x"0000"; rd_ack(j) <= x"0000";
                    tx_alvo(j) <= x"0000"; rx_rd(j) <= x"0000"; tx_wr(j) <= x"0000";
                    ir(j) <= "00000";
                  -- Ponteiros de 16 bits: o byte alto espera em 'alto' e os dois entram juntos,
                  -- para o Apple nunca ver um valor pela metade.
                  when 32 | 34 | 40 | 42 | 48 | 50 | 56 | 58 => alto <= byte;
                  when 33 | 41 | 49 | 57 => rx_wr(j) <= alto & byte;
                  when 35 | 43 | 51 | 59 => tx_rd(j) <= alto & byte;
                  when others => null;
                end case;
                sa <= sa + 1;
              end if;
            elsif sa(15) = '0' then so <= rq; sa <= sa + 1;
            else
              -- registradores: o byte alto congela o baixo
              case sa(2 downto 1) is
                when "00" => pr := rx_wr(j);
                when "01" => pr := tx_rd(j);
                when "10" => pr := tx_alvo(j);
                when others => pr := rd_ack(j);
              end case;
              if sa(5) = '1' then
                if sa(0) = '0' then so <= pr(15 downto 8); snap <= pr(7 downto 0); else so <= snap; end if;
              elsif sa(5 downto 0) = 0 then so <= limpa & "00" & ev & pend;
              elsif sa(5 downto 0) = 1 then so <= x"A5";
              else so <= modo;
              end if;
              sa <= sa + 1;
            end if;
        end case;
      end if;
      -- leitura antecipada do proximo byte
      cheio <= '0';
      if tem = '1' and fase >= 2 and cmd = x"03" then cheio <= '1'; end if;
      if cheio = '1' and sa(15) = '0' then sreq <= '1'; end if;
      if b_ack = '1' and limpa = '0' and swe = '1' then sa <= sa + 1; end if;

      -- Apple ----------------------------------------------------------------
      if phase_f = '1' and meu = '1' then
        usado <= '1';
        if we = '1' then
          case a(1 downto 0) is
            when "00" => modo <= din; if din(7) = '1' then zera := '1'; end if;
            when "01" => e(14 downto 8) <= din(6 downto 0);
            when "10" => e(7 downto 0) <= din;
            when others =>
              if sock = '1' then
                case to_integer(r) is
                  when 16#01# =>
                    -- Comando do socket.  RECV ($40) so libera espaco e e resolvido aqui mesmo;
                    -- os outros ficam pendentes ate o ESP atender.
                    if din = x"40" then rd_ack(k) <= rx_rd(k);
                    elsif din /= 0 then
                      pend(k) <= '1';
                      if din = x"20" then tx_alvo(k) <= tx_wr(k); end if;
                    end if;
                  when 16#02# => ir(k) <= ir(k) and not din(4 downto 0);
                  when 16#24# => tx_wr(k)(15 downto 8) <= din;
                  when 16#25# => tx_wr(k)(7 downto 0) <= din;
                  when 16#28# => rx_rd(k)(15 downto 8) <= din;
                  when 16#29# => rx_rd(k)(7 downto 0) <= din;
                  when others => null;
                end case;
              elsif e = 0 then if din(7) = '1' then zera := '1'; end if;
              elsif e = 16#1B# then tmsr <= din;
              end if;
          end case;
        end if;
        -- Autoincremento do W5100, com a volta no fim dos buffers de TX e RX.
        if a(1 downto 0) = "11" and modo(1) = '1' then
          if e = 16#5FFF# then e <= to_unsigned(16#4000#, 15);
          elsif e = 16#7FFF# then e <= to_unsigned(16#6000#, 15);
          else e <= e + 1;
          end if;
        end if;
      end if;

      -- Reset do Apple ou do W5100 (bit 7 do modo): refaz os registradores.
      rst_d <= reset;
      if rst_d = '1' and reset = '0' then zera := '1'; modo <= x"00"; end if;
      if zera = '1' then
        if a(1 downto 0) = "00" then modo <= x"00"; e <= (others => '0'); end if;
        limpa <= '1'; lc <= (others => '0'); lreq <= '1';
        tmsr <= x"55";
        pend <= "0000";
        if usado = '1' or meu = '1' then ev <= '1'; end if;
        for i in 0 to 3 loop
          ir(i) <= "00000"; rd_ack(i) <= rx_wr(i); tx_alvo(i) <= tx_rd(i);
          rx_rd(i) <= x"0000"; tx_wr(i) <= x"0000";
        end loop;
      elsif limpa = '1' and b_ack = '1' then
        if lc = "100101111" then limpa <= '0';
        else
          lreq <= '1';
          if lc(5 downto 0) = 47 then lc <= (lc(8 downto 6) + 1) & "000000"; else lc <= lc + 1; end if;
        end if;
      end if;
      if rstn = '0' then limpa <= '0'; pend <= "0000"; ev <= '0'; usado <= '0'; end if;
    end if;
  end process;
end architecture;

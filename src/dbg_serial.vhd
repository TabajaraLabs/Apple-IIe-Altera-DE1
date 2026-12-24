-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- dbg_serial - depuracao do Apple //e pela RS-232 (115200 8N1) - v1.05
-- Comandos (terminados em CR; o prompt e "> "):
--   V            versao
--   S            PC A X Y P SP e chaves de software
--   Maaaaa       16 bytes da RAM (aaaaa em hex; 1aaaa = RAM auxiliar)
--   Ppp          pagina de 256 bytes (ppp em hex; 1pp = auxiliar)
--   Waaaaa:dd..  escreve bytes
--   Khh          digita a tecla de codigo ASCII hh
--   "texto       digita o texto e Return
--   Bn           velocidade: 0=115200, 5=230400, 6=460800 (volta sozinha a
--                115200 se nao receber um V na velocidade nova em 8 s)
--   R            Reset        C  partida a frio
-- O acesso a SRAM usa o inicio da fase da CPU (PHI0=1) quando ela nao esta
-- escrevendo; o 65C02 nao e parado.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity dbg_serial is
  generic (DIV : natural := 124;      -- 14,286 MHz / 115200
           GAP : natural := 14286;    -- ~1 ms entre teclas
           SW_WAIT : natural := 2857143;     -- 200 ms: tempo da ponte mudar
           SW_PROVA : natural := 114285714); -- 8 s para confirmar com V
  port (
    clk, rstn : in std_logic;
    rxd : in std_logic;
    txd : out std_logic;
    -- SRAM
    phi0, cpu_we : in std_logic;
    mem_cyc  : out std_logic;                       -- depurador dono da SRAM
    mem_vai  : out std_logic;                       -- vai usar a SRAM nesta fase PHI0=1
    mem_we   : out std_logic;                       -- pulso de escrita
    mem_wr   : out std_logic;                       -- ciclo e de escrita
    mem_addr : out std_logic_vector(16 downto 0);   -- bit 16 = auxiliar
    mem_dout : out std_logic_vector(7 downto 0);
    mem_din  : in  std_logic_vector(15 downto 0);
    -- estado do Apple
    regs : in std_logic_vector(63 downto 0);        -- PC SP P Y X A
    sw   : in std_logic_vector(15 downto 0);
    -- teclado
    key_read : in std_logic;                        -- Apple leu $C010
    key_new  : in std_logic;                        -- tecla do PS/2
    key_code : out std_logic_vector(6 downto 0);
    key_use  : out std_logic;                       -- usar tecla do depurador
    key_pend : out std_logic;
    -- controle
    do_reset, do_cold : out std_logic);
end entity;

architecture rtl of dbg_serial is
  -- recepcao
  signal rx_s : std_logic_vector(2 downto 0) := "111";
  signal rx_cnt : natural range 0 to DIV := 0;
  signal rx_bit : natural range 0 to 9 := 0;
  signal rx_sh, rx_data : std_logic_vector(7 downto 0) := x"00";
  signal rx_ok : std_logic := '0';
  -- transmissao
  signal tx_cnt : natural range 0 to DIV := 0;
  signal tx_bit : natural range 0 to 10 := 0;
  signal tx_sh  : std_logic_vector(9 downto 0) := (others => '1');
  signal tx_go  : std_logic := '0';
  signal tx_data : std_logic_vector(7 downto 0) := x"00";

  -- Estados: espera o comando (IDLE), junta argumentos (ARGS, WDATA, TEXT), executa
  -- (EXEC) e responde (OUT_*).  SPD_* negocia a troca de velocidade com a ponte do PC.
  type st_t is (BANNER, IDLE, ARGS, WDATA, TEXT, EXEC, RD_REQ, RD_WAIT,
                OUT_ADDR, OUT_BYTE, OUT_EOL, OUT_STAT, OUT_STR, OUT_PROMPT,
                SPD_ASK, SPD_WAIT, SPD_OK);
  signal st : st_t := BANNER;
  signal cmd : std_logic_vector(7 downto 0) := x"00";
  -- velocidade
  signal bdiv : natural range 0 to DIV := DIV;
  signal spd : std_logic_vector(7 downto 0) := x"30";   -- '0', '5' ou '6'
  signal waitc : natural range 0 to SW_WAIT := 0;
  signal prova : natural range 0 to SW_PROVA := 0;
  -- num: numero em hex que esta sendo digitado.  snap: foto dos registradores da CPU.
  signal num : unsigned(19 downto 0) := (others => '0');
  signal addr : unsigned(16 downto 0) := (others => '0');
  signal idx : natural range 0 to 63 := 0;
  signal col : natural range 0 to 15 := 0;
  signal lines : natural range 0 to 15 := 0;
  signal rbyte : std_logic_vector(7 downto 0) := x"00";
  signal hi_nib : std_logic_vector(3 downto 0) := x"0";
  signal have_hi : std_logic := '0';
  signal str_err : std_logic := '0';
  signal snap : std_logic_vector(79 downto 0) := (others => '0');

  -- acesso a memoria
  signal req, req_wr, done : std_logic := '0';
  signal wbyte : std_logic_vector(7 downto 0) := x"00";
  signal ph : natural range 0 to 7 := 0;
  signal cyc : natural range 0 to 3 := 0;

  -- fila de teclas
  type fifo_t is array (0 to 255) of std_logic_vector(6 downto 0);
  signal fifo : fifo_t;
  signal wp, wp_d, rp : unsigned(7 downto 0) := (others => '0');
  signal fq : std_logic_vector(6 downto 0) := (others => '0');
  signal push : std_logic := '0';
  signal pdata : std_logic_vector(6 downto 0) := (others => '0');
  signal pend, use_i : std_logic := '0';
  signal gapc : natural range 0 to GAP := 0;
  signal cold_c : unsigned(16 downto 0) := (others => '0');
  signal rst_c  : unsigned(16 downto 0) := (others => '0');

  -- Letra hex -> valor (-1 se nao for hex) e o contrario.
  function hexv(c : std_logic_vector(7 downto 0)) return integer is
    variable u : integer := to_integer(unsigned(c));
  begin
    if u >= 48 and u <= 57 then return u - 48;
    elsif u >= 65 and u <= 70 then return u - 55;
    elsif u >= 97 and u <= 102 then return u - 87;
    else return -1;
    end if;
  end function;

  function hexc(n : std_logic_vector(3 downto 0)) return std_logic_vector is
    variable u : integer := to_integer(unsigned(n));
  begin
    if u < 10 then return std_logic_vector(to_unsigned(48 + u, 8));
    else return std_logic_vector(to_unsigned(55 + u, 8));
    end if;
  end function;

  function ch(c : character) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(character'pos(c), 8));
  end function;

  constant MSG_VER : string := "A2DBG 1.05" & CR & LF;
  constant MSG_ERR : string := "?" & CR & LF;
  -- modelo da linha de estado: '.' = proximo digito hex do instantaneo
  constant MSG_ST : string := "PC=.... SP=.... P=.. Y=.. X=.. A=.. SW=...." & CR & LF;
  signal vai : std_logic := '0';
begin
  -- recepcao ---------------------------------------------------------------
  process (clk) begin
    if rising_edge(clk) then
      rx_s <= rx_s(1 downto 0) & rxd;
      rx_ok <= '0';
      if rx_bit = 0 then
        if rx_s(2) = '0' then rx_bit <= 1; rx_cnt <= bdiv/2; end if;
      elsif rx_cnt /= 0 then
        rx_cnt <= rx_cnt - 1;
      else
        rx_cnt <= bdiv - 1;
        if rx_bit = 1 then                        -- meio do start
          if rx_s(2) = '0' then rx_bit <= 2; else rx_bit <= 0; end if;
        else
          rx_sh <= rx_s(2) & rx_sh(7 downto 1);
          if rx_bit = 9 then
            rx_bit <= 0; rx_data <= rx_s(2) & rx_sh(7 downto 1); rx_ok <= '1';
          else
            rx_bit <= rx_bit + 1;
          end if;
        end if;
      end if;
    end if;
  end process;

  -- transmissao ------------------------------------------------------------
  process (clk) begin
    if rising_edge(clk) then
      if tx_bit = 0 then
        if tx_go = '1' then
          tx_sh <= '1' & tx_data & '0'; tx_bit <= 10; tx_cnt <= bdiv - 1;
        end if;
      elsif tx_cnt /= 0 then
        tx_cnt <= tx_cnt - 1;
      else
        tx_cnt <= bdiv - 1;
        tx_sh <= '1' & tx_sh(9 downto 1);
        tx_bit <= tx_bit - 1;
      end if;
    end if;
  end process;
  txd <= tx_sh(0) when tx_bit /= 0 else '1';

  -- interpretador ----------------------------------------------------------
  process (clk)
    variable h : integer;
    variable free : boolean;

    procedure send(b : std_logic_vector(7 downto 0)) is
    begin
      tx_data <= b; tx_go <= '1';
    end procedure;
  begin
    if rising_edge(clk) then
      tx_go <= '0'; push <= '0';
      -- free: o transmissor pode receber mais um byte.
      free := tx_bit = 0 and tx_go = '0';
      if done = '1' then req <= '0'; end if;
      if cold_c /= 0 then cold_c <= cold_c - 1; end if;
      if rst_c /= 0 then rst_c <= rst_c - 1; end if;
      if prova /= 0 then
        prova <= prova - 1;
        if prova = 1 then bdiv <= DIV; end if;      -- sem confirmacao: volta
      end if;

      case st is
        when BANNER =>
          idx <= 1; str_err <= '0'; st <= OUT_STR;

        when IDLE =>
          if rx_ok = '1' and rx_data /= x"0A" and rx_data /= x"0D" and rx_data /= x"20" then
            cmd <= rx_data and x"DF"; num <= (others => '0'); have_hi <= '0';
            if rx_data = x"22" then cmd <= x"22"; st <= TEXT; else st <= ARGS; end if;
          elsif rx_ok = '1' and rx_data = x"0D" then
            st <= OUT_PROMPT; idx <= 0;
          end if;

        when ARGS =>
          if rx_ok = '1' then
            h := hexv(rx_data);
            if rx_data = x"0D" then st <= EXEC;
            elsif rx_data = x"3A" and cmd = ch('W') then
              addr <= num(16 downto 0); have_hi <= '0'; st <= WDATA;
            elsif h >= 0 then
              num <= num(15 downto 0) & to_unsigned(h, 4);
            end if;
          end if;

        when WDATA =>
          if rx_ok = '1' then
            h := hexv(rx_data);
            if rx_data = x"0D" then st <= OUT_PROMPT; idx <= 0;
            elsif h >= 0 then
              if have_hi = '0' then
                hi_nib <= std_logic_vector(to_unsigned(h, 4)); have_hi <= '1';
              else
                wbyte <= hi_nib & std_logic_vector(to_unsigned(h, 4));
                req <= '1'; req_wr <= '1'; have_hi <= '0';
              end if;
            end if;
          end if;
          if done = '1' then addr <= addr + 1; end if;

        when TEXT =>
          if rx_ok = '1' and rx_data /= x"0A" then
            pdata <= rx_data(6 downto 0); push <= '1';
            if rx_data = x"0D" then st <= OUT_PROMPT; idx <= 0; end if;
          end if;

        when EXEC =>
          st <= OUT_PROMPT; idx <= 0;
          if cmd = ch('B') and (num(3 downto 0) = 0 or num(3 downto 0) = 5
                                 or num(3 downto 0) = 6) then
            spd <= x"3" & std_logic_vector(num(3 downto 0));
            prova <= 0; idx <= 0; st <= SPD_ASK;
          elsif cmd = ch('V') then
            prova <= 0;
            idx <= 1; str_err <= '0'; st <= OUT_STR;
          elsif cmd = ch('S') then
            snap <= regs & sw; idx <= 1; st <= OUT_STAT;
          elsif cmd = ch('M') then
            addr <= num(16 downto 0); lines <= 0; col <= 0; idx <= 0; st <= OUT_ADDR;
          elsif cmd = ch('P') then
            addr <= num(8 downto 0) & x"00"; lines <= 15; col <= 0; idx <= 0; st <= OUT_ADDR;
          elsif cmd = ch('K') then
            pdata <= std_logic_vector(num(6 downto 0)); push <= '1';
          elsif cmd = ch('R') then
            rst_c <= (others => '1');
          elsif cmd = ch('C') then
            cold_c <= (others => '1');
          else
            idx <= 1; str_err <= '1'; st <= OUT_STR;
          end if;

        when SPD_ASK =>                 -- ESC 01 'B' n na velocidade atual
          if free then
            case idx is
              when 0 => send(x"1B"); idx <= 1;
              when 1 => send(x"01"); idx <= 2;
              when 2 => send(ch('B')); idx <= 3;
              when others => send(spd); waitc <= SW_WAIT; st <= SPD_WAIT;
            end case;
          end if;

        when SPD_WAIT =>                -- espera a ponte mudar e muda tambem
          if free then
            if waitc /= 0 then waitc <= waitc - 1;
            else
              idx <= 0;
              if spd = x"30" then bdiv <= DIV; st <= OUT_PROMPT;
              else
                if spd = x"35" then bdiv <= (DIV + 1)/2; else bdiv <= (DIV + 1)/4; end if;
                prova <= SW_PROVA; st <= SPD_OK;
              end if;
            end if;
          end if;

        when SPD_OK =>                  -- ESC 01 'B' 'K' na velocidade nova
          if free then
            case idx is
              when 0 => send(x"1B"); idx <= 1;
              when 1 => send(x"01"); idx <= 2;
              when 2 => send(ch('B')); idx <= 3;
              when others => send(ch('K')); idx <= 0; st <= OUT_PROMPT;
            end case;
          end if;

        when OUT_ADDR =>                -- "aaaaa:"
          if free then
            case idx is
              when 0 => send(hexc("000" & addr(16)));
              when 1 => send(hexc(std_logic_vector(addr(15 downto 12))));
              when 2 => send(hexc(std_logic_vector(addr(11 downto 8))));
              when 3 => send(hexc(std_logic_vector(addr(7 downto 4))));
              when 4 => send(hexc(std_logic_vector(addr(3 downto 0))));
              when others => send(ch(':'));
            end case;
            if idx = 5 then st <= RD_REQ; else idx <= idx + 1; end if;
          end if;

        when RD_REQ =>
          req <= '1'; req_wr <= '0'; st <= RD_WAIT;

        when RD_WAIT =>
          if done = '1' then
            if addr(16) = '1' then rbyte <= mem_din(15 downto 8);
            else rbyte <= mem_din(7 downto 0); end if;
            idx <= 0; st <= OUT_BYTE;
          end if;

        when OUT_BYTE =>                -- " dd"
          if free then
            case idx is
              when 0 => send(x"20"); idx <= 1;
              when 1 => send(hexc(rbyte(7 downto 4))); idx <= 2;
              when others =>
                send(hexc(rbyte(3 downto 0)));
                addr <= addr + 1;
                if col = 15 then col <= 0; idx <= 0; st <= OUT_EOL;
                else col <= col + 1; st <= RD_REQ; end if;
            end case;
          end if;

        when OUT_EOL =>
          if free then
            if idx = 0 then send(x"0D"); idx <= 1;
            else
              send(x"0A"); idx <= 0;
              if lines = 0 then st <= OUT_PROMPT;
              else lines <= lines - 1; st <= OUT_ADDR; end if;
            end if;
          end if;

        when OUT_STAT =>
          if free then
            if MSG_ST(idx) = '.' then
              send(hexc(snap(79 downto 76)));
              snap <= snap(75 downto 0) & x"0";
            else
              send(ch(MSG_ST(idx)));
            end if;
            if idx = MSG_ST'length then st <= OUT_PROMPT; idx <= 0;
            else idx <= idx + 1; end if;
          end if;

        when OUT_STR =>
          if free then
            if str_err = '1' then
              send(ch(MSG_ERR(idx)));
              if idx = MSG_ERR'length then st <= OUT_PROMPT; idx <= 0;
              else idx <= idx + 1; end if;
            else
              send(ch(MSG_VER(idx)));
              if idx = MSG_VER'length then st <= OUT_PROMPT; idx <= 0;
              else idx <= idx + 1; end if;
            end if;
          end if;

        when OUT_PROMPT =>
          if free then
            if idx = 0 then send(ch('>')); idx <= 1;
            else send(x"20"); st <= IDLE; end if;
          end if;
      end case;

      if rstn = '0' then st <= BANNER; req <= '0'; bdiv <= DIV; prova <= 0; end if;
    end if;
  end process;

  -- SRAM: conta os ciclos desde o inicio de PHI0=1 -------------------------
  process (clk) begin
    if rising_edge(clk) then
      done <= '0';
      -- Avisa os outros usuarios da SRAM uma fase antes; assim ninguem e interrompido.
      if phi0 = '0' then vai <= req and not done; end if;
      if phi0 = '0' then ph <= 0;
      elsif ph /= 7 then ph <= ph + 1;
      end if;
      if cyc = 0 then
        if vai = '1' and req = '1' and done = '0' and phi0 = '1' and ph = 1 and cpu_we = '0' then
          cyc <= 1;
        end if;
      elsif cyc = 3 or (cyc = 2 and req_wr = '0') then
        cyc <= 0;
        if req_wr = '1' then done <= '1'; end if;
      else
        cyc <= cyc + 1;
      end if;
      if cyc = 1 and req_wr = '0' then done <= '1'; end if;
    end if;
  end process;
  -- leitura: endereco nos ciclos 1 e 2; o dado e capturado no fim do ciclo 2
  -- escrita: endereco/dado nos ciclos 1 a 3, pulso de WE no ciclo 2
  mem_cyc  <= '1' when cyc /= 0 else '0';
  mem_we   <= '1' when cyc = 2 and req_wr = '1' else '0';
  mem_wr   <= req_wr;
  mem_vai  <= vai;
  mem_addr <= std_logic_vector(addr);
  mem_dout <= wbyte;

  -- teclado ----------------------------------------------------------------
  process (clk) begin
    if rising_edge(clk) then
      -- Fila de 255 teclas.  So entrega a proxima depois que o Apple leu a anterior
      -- ($C010) e passou ~1 ms, senao o programa perderia letras.
      if push = '1' and wp + 1 /= rp then
        fifo(to_integer(wp)) <= pdata; wp <= wp + 1;
      end if;
      fq <= fifo(to_integer(rp));
      wp_d <= wp;                     -- a leitura da fila tem 1 ciclo de atraso
      if key_read = '1' and pend = '1' then pend <= '0'; gapc <= GAP; end if;
      if gapc /= 0 then gapc <= gapc - 1; end if;
      if pend = '0' and gapc = 0 and wp /= rp and wp_d /= rp then
        key_code <= fq; pend <= '1'; use_i <= '1'; rp <= rp + 1; gapc <= 3;
      end if;
      -- Uma tecla do teclado de verdade tem preferencia sobre as da serial.
      if key_new = '1' then use_i <= '0'; pend <= '0'; end if;
      if rstn = '0' then wp_d <= (others => '0'); wp <= (others => '0'); rp <= (others => '0'); pend <= '0'; use_i <= '0'; end if;
    end if;
  end process;
  key_use  <= use_i;
  key_pend <= pend;
  do_reset <= '1' when rst_c /= 0 else '0';
  do_cold  <= '1' when cold_c /= 0 else '0';
end architecture;

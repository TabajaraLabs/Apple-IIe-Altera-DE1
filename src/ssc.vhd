-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- ssc - Super Serial Card para o slot 1 (ACIA 6551) - DE1 v1.17
--   $C091 chaves SW1, $C092 chaves SW2, $C098-$C09B 6551: dado, estado, comando, controle
-- Depois do reset o comando vale 00 (6551 da Rockwell): com 02 a ROM da placa nao se inicializa.
--   $C09F (so desta versao): bit 0 liga a saida na entrada, para teste;
--         bit 1 fica com a RS-232 da DE1 (como a chave SW7) ate o reset
-- Chaves fixas: 9600 bps, 8 bits, sem paridade, 1 parada, modo de comunicacao, sem LF.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ssc is
  port (
    clk, reset, phase_f : in std_logic;           -- 14,2857 MHz
    a : in unsigned(3 downto 0);
    din : in unsigned(7 downto 0);
    we, dev_sel : in std_logic;
    dout : out unsigned(7 downto 0);
    irq_n : out std_logic;
    rxd : in std_logic;
    txd : out std_logic;
    porta : out std_logic);                       -- pede a RS-232 da placa
end entity;

architecture rtl of ssc is
  -- Gerador de velocidade por acumulador: soma INC a cada relogio e o estouro de 24
  -- bits da 16 vezes a velocidade.  O codigo 0 (relogio externo na 6551) vale 115200.
  type inc_t is array (0 to 15) of natural range 0 to 2164663;
  -- 16 x velocidade x 2^24 / 14285714
  constant INC : inc_t := (2164663, 940, 1409, 2065, 2529, 2819, 5637, 11274, 22549, 33823, 45097, 67646, 90194, 135291, 180389, 360777);
  signal fase : unsigned(24 downto 0) := (others => '0');
  signal t16 : std_logic := '0';
  signal cmd, ctl, rdr, tdr : unsigned(7 downto 0) := x"00";
  signal tdre, rdrf, ovr, fe, pe, irq, teste, pt : std_logic := '0';
  signal rx_s : std_logic_vector(2 downto 0) := "111";
  signal rx : std_logic;
  signal rst : unsigned(3 downto 0) := x"0";      -- dezesseis avos do bit
  signal rb, tb : natural range 0 to 11 := 0;
  signal rsh, tsh : unsigned(7 downto 0) := x"00";
  signal rp, tp, tx, rxok : std_logic := '1';
  signal tt : unsigned(4 downto 0) := (others => '0');
  signal nbits : natural range 5 to 8;
  signal par : std_logic;
begin
  -- O registrador de controle diz os bits por caractere; o de comando, a paridade.
  nbits <= 8 - to_integer(ctl(6 downto 5));
  par <= cmd(5);
  rx <= tx when teste = '1' else rx_s(2);
  txd <= tx or teste;
  irq_n <= not irq;
  porta <= pt;

  -- Leitura.  As duas primeiras linhas sao as chaves da placa, lidas pela ROM.
  dout <= "11101100" when a = 1 else
          "01010010" when a = 2 else
          rdr when a = 8 else
          irq & "00" & tdre & rdrf & ovr & fe & pe when a = 9 else
          cmd when a = 10 else
          ctl when a = 11 else x"FF";

  process (clk)
    variable d : unsigned(7 downto 0);
    variable p : std_logic;
  begin
    if rising_edge(clk) then
      rx_s <= rx_s(1 downto 0) & rxd;
      fase <= ('0' & fase(23 downto 0)) + INC(to_integer(ctl(3 downto 0)));
      t16 <= fase(24);

      -- transmissao: 0 parado, 1 partida, dados, paridade, parada
      if t16 = '1' then
        if tb /= 0 then
          if tt = 15 then
            tt <= (others => '0');
            if tb <= nbits then
              tx <= tsh(0); tp <= tp xor tsh(0); tsh <= '0' & tsh(7 downto 1); tb <= tb + 1;
            elsif tb = nbits + 1 and par = '1' then
              case cmd(7 downto 6) is
                when "00" => tx <= not tp;                 -- impar
                when "01" => tx <= tp;                     -- par
                when "10" => tx <= '1';
                when others => tx <= '0';
              end case;
              tb <= 10;
            -- Bit de parada (dois se o bit 7 do controle estiver ligado).
            elsif tb /= 11 then
              tx <= '1';
              if ctl(7) = '1' and tb /= 11 then tb <= 11; else tb <= 0; end if;
            else tb <= 0;
            end if;
          else tt <= tt + 1;
          end if;
        elsif tt /= 0 then
          if tt = 16 then tt <= (others => '0'); else tt <= tt + 1; end if;   -- termina a parada
        elsif tdre = '0' then
          tsh <= tdr; tdre <= '1'; tx <= '0'; tp <= '0'; tb <= 1;
          if cmd(3 downto 2) = "01" then irq <= '1'; end if;
        end if;
      end if;

      -- recepcao
      if t16 = '1' then
        if rb = 0 then
          rst <= x"0";
          if rx = '0' and rxok = '1' then rb <= 1; end if;
          if rx = '1' then rxok <= '1'; end if;
        else
          rst <= rst + 1;
          -- Confere a partida no meio do bit e dai em diante amostra sempre no meio.
          if rst = 6 and rb = 1 then
            if rx = '1' then rb <= 0; else rb <= 2; rp <= '0'; rsh <= x"00"; end if;
          elsif rst = 6 then
            if rb <= nbits + 1 then
              rsh <= rx & rsh(7 downto 1); rp <= rp xor rx; rb <= rb + 1;
            elsif rb = nbits + 2 and par = '1' then
              rp <= rp xor rx; rb <= 11;
            else
              rb <= 0;
              rxok <= rx;
              if cmd(0) = '1' then
                d := shift_right(rsh, 8 - nbits);
                -- O Apple nao leu o anterior a tempo: marca atropelamento e mantem o antigo.
                if rdrf = '1' then ovr <= '1'; else rdr <= d; end if;
                rdrf <= '1';
                fe <= not rx;
                p := '0';
                if par = '1' and cmd(7) = '0' then p := not (rp xor cmd(6)); end if;
                pe <= p;
                if cmd(1) = '0' then irq <= '1'; end if;
              end if;
            end if;
          end if;
        end if;
      end if;

      if phase_f = '1' and dev_sel = '1' then
        if we = '1' then
          -- Escritas do Apple nos registradores da 6551.
          case to_integer(a) is
            when 8 => tdr <= din; tdre <= '0';
            when 9 => cmd(4 downto 0) <= "00000"; ovr <= '0';
            when 10 => cmd <= din;
            when 11 => ctl <= din;
            when 15 => teste <= din(0); pt <= din(1);
            when others => null;
          end case;
        elsif a = 8 then rdrf <= '0'; ovr <= '0'; fe <= '0'; pe <= '0';
        elsif a = 9 then irq <= '0';
        end if;
      end if;
      if reset = '1' then
        cmd <= x"00"; ctl <= x"00"; tdre <= '1'; rdrf <= '0'; ovr <= '0'; fe <= '0'; pe <= '0'; irq <= '0';
        tb <= 0; tt <= (others => '0'); tx <= '1'; rb <= 0; teste <= '0'; pt <= '0'; rdr <= x"00";
      end if;
    end if;
  end process;
end architecture;

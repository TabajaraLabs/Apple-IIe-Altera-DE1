-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- Appli-Card (PCPI) / Appli-Clone para o slot 5 - DE1 v1.12
-- Z80 (T80) a 14,3 MHz, com ROM de boot reduzida e 6 bancos de 64 KB na parte
-- livre da SRAM da DE1. Mapa conforme Appli-Card_analise_v2 (pcpi_intf.v).
--
-- Apple ($C0Dx): 0 le o byte do Z80 | 1 escreve para o Z80 | 2 D7=1: o Z80 ainda
--   nao leu | 3 D7=1: ha byte do Z80 | 5 reseta o Z80. $C5xx espelha o byte.
-- Z80: 00h OUT para o 6502 | 20h IN do 6502 | 40h estado (D7 ha byte, D0 o 6502
--   ainda nao leu) | 60h D0=1 ROM em 0000-7FFF | C0h banco (D3-D1; D6=0 mantem
--   E000-FFFF no banco 0).
--
-- A SRAM e do Apple nos 2 ultimos relogios de cada meia fase de PHI0 (leitura do
-- video e do 6502); o Z80 usa os 5 primeiros, menos quando o 6502 grava ou o
-- depurador trabalha. Fora da vez, o Z80 espera (WAIT).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.T80_Pack.all;

entity appli_card is
  port (
    clk : in std_logic;                         -- 14,3 MHz
    reset : in std_logic;
    phase_r, phase_f, phi0 : in std_logic;
    -- barramento do Apple
    a : in unsigned(15 downto 0);
    din : in unsigned(7 downto 0);
    we, dev_sel : in std_logic;
    dout : out unsigned(7 downto 0);
    -- SRAM
    cede : in std_logic := '0';                 -- ciclo rapido do 6502 na SRAM
    gravando : out std_logic;                   -- escrita de 3 relogios em curso
    ocupada : in std_logic;                     -- 6502 gravando ou depurador (PHI0=1)
    dono : out std_logic;                       -- o Z80 esta com a SRAM
    escreve : out std_logic;                    -- o dono dirige os dados
    we_n : out std_logic;
    ram_a : out std_logic_vector(17 downto 0);
    ram_alto : out std_logic;                   -- byte alto da palavra
    ram_do : out std_logic_vector(7 downto 0);
    ram_di : in std_logic_vector(15 downto 0));
end entity;

architecture rtl of appli_card is
  signal rst_n : std_logic := '0';
  signal rcont : unsigned(4 downto 0) := (others => '0');
  signal wait_n, iorq, noread, write : std_logic;
  signal za : std_logic_vector(15 downto 0);
  signal zdi, zdi_r, zdo, rom_q : std_logic_vector(7 downto 0) := x"00";
  signal m, t : std_logic_vector(2 downto 0);
  -- As duas "caixas de correio": um byte em cada sentido e o aviso de cheia.
  signal para80, para65 : std_logic_vector(7 downto 0) := x"00";
  signal cheio80, cheio65 : std_logic := '0';
  signal rom_on, comum : std_logic := '1';
  signal banco : std_logic_vector(2 downto 0) := "000";
  signal bk : std_logic_vector(2 downto 0);
  signal conta : unsigned(2 downto 0) := "111";
  signal t2, le_mem, esc_mem, usa_rom, usa_ram, vez_le, vez_esc, le_ja : std_logic;
  signal est : unsigned(1 downto 0) := "00";
  signal we_ff : std_logic := '1';
begin
  -- T80 a 14,3 MHz.  WAIT segura o Z80 enquanto a SRAM esta com o Apple.
  z : T80
    generic map (Mode => 0, IOWait => 1)
    port map (
      RESET_n => rst_n, CLK_n => clk, CEN => '1', WAIT_n => wait_n,
      INT_n => '1', NMI_n => '1', BUSRQ_n => '1', M1_n => open, IORQ => iorq,
      NoRead => noread, Write => write, RFSH_n => open, HALT_n => open,
      BUSAK_n => open, A => za, DInst => zdi, DI => zdi_r, DO => zdo,
      MC => m, TS => t, IntCycle_n => open, IntE => open, Stop => open);

  rom : entity work.appli_rom port map (a => za(10 downto 0), q => rom_q);

  -- memoria
  t2 <= '1' when t = "010" else '0';
  le_mem <= t2 when m = "001" or (iorq = '0' and noread = '0' and write = '0') else '0';
  esc_mem <= t2 when m /= "001" and iorq = '0' and write = '1' else '0';
  -- O topo da memoria (E000-FFFF) e comum a todos os bancos: o CP/M mora la.
  bk <= "000" when comum = '1' and za(15 downto 13) = "111" else banco;
  usa_rom <= rom_on and not za(15);
  usa_ram <= '1' when usa_rom = '0' and bk(2 downto 1) /= "11" else '0';

  gravando <= '1' when est /= 0 else '0';
  -- Janelas em que o Z80 pode usar a SRAM: 5 relogios para ler, 3 para gravar.
  vez_le <= '1' when cede = '0' and conta <= 4 and (phi0 = '0' or ocupada = '0') else '0';
  vez_esc <= '1' when cede = '0' and conta <= 2 and (phi0 = '0' or ocupada = '0') else '0';
  le_ja <= le_mem and usa_ram and vez_le;

  process (clk) begin
    if rising_edge(clk) then
      if phase_r = '1' or phase_f = '1' then conta <= "000";
      elsif conta /= 7 then conta <= conta + 1;
      end if;
      -- escrita em 3 relogios: endereco, pulso de WE, folga
      we_ff <= '1';
      case est is
        when "00" =>
          if esc_mem = '1' and usa_ram = '1' and vez_esc = '1' and rst_n = '1' then
            est <= "01"; we_ff <= '0';
          end if;
        when "01" => est <= "10";
        when others => est <= "00";
      end case;
    end if;
  end process;

  wait_n <= vez_le when le_mem = '1' and usa_ram = '1' else
            est(1) when esc_mem = '1' and usa_ram = '1' else '1';
  dono <= '1' when le_ja = '1' or est /= 0 or (esc_mem = '1' and usa_ram = '1' and vez_esc = '1') else '0';
  escreve <= esc_mem;
  we_n <= we_ff;
  -- Bancos 0 a 5 nas partes livres da SRAM; bk(0) escolhe o byte da palavra de 16 bits.
  ram_a <= std_logic_vector(unsigned(bk(2 downto 1)) + 1) & za;
  ram_alto <= bk(0);
  ram_do <= zdo;

  -- O que o Z80 le: caixa de correio, estado, ROM ou RAM.
  process (iorq, m, za, para80, cheio80, cheio65, usa_rom, usa_ram, rom_q, bk, ram_di) begin
    if iorq = '1' and m /= "001" then
      case za(7 downto 5) is
        when "001" => zdi <= para80;
        when "010" => zdi <= cheio80 & "111111" & cheio65;
        when others => zdi <= x"FF";
      end case;
    elsif usa_rom = '1' then zdi <= rom_q;
    elsif usa_ram = '0' then zdi <= x"FF";
    elsif bk(0) = '1' then zdi <= ram_di(15 downto 8);
    else zdi <= ram_di(7 downto 0);
    end if;
  end process;

  -- caixas de correio, registradores e reset
  process (clk) begin
    if rising_edge(clk) then
      if t2 = '1' and wait_n = '1' then zdi_r <= zdi; end if;

      if iorq = '1' and m /= "001" and t = "011" then
        if write = '1' then
          case za(7 downto 5) is
            when "000" => para65 <= zdo; cheio65 <= '1';
            when "011" => rom_on <= zdo(0);
            when "110" => banco <= zdo(3 downto 1); comum <= not zdo(6);
            when others => null;
          end case;
        elsif za(7 downto 5) = "001" then cheio80 <= '0';
        end if;
      end if;

      if rcont /= 31 then rcont <= rcont + 1; rst_n <= '0'; else rst_n <= '1'; end if;

      if phase_f = '1' and dev_sel = '1' then
        case a(2 downto 0) is
          when "000" => if we = '0' then cheio65 <= '0'; end if;
          when "001" => if we = '1' then para80 <= std_logic_vector(din); cheio80 <= '1'; end if;
          when "101" => rcont <= (others => '0');
          when others => null;
        end case;
      end if;
      if reset = '1' then rcont <= (others => '0'); end if;
      if rst_n = '0' then
        cheio80 <= '0'; cheio65 <= '0';
        rom_on <= '1'; comum <= '1'; banco <= "000";
      end if;
    end if;
  end process;

  process (a, dev_sel, para65, cheio80, cheio65) begin
    dout <= unsigned(para65);
    if dev_sel = '1' then
      case a(2 downto 0) is
        when "000" => dout <= unsigned(para65);
        when "010" => dout <= cheio80 & "1111111";
        when "011" => dout <= cheio65 & "1111111";
        when others => dout <= x"FF";
      end case;
    end if;
  end process;
end architecture;

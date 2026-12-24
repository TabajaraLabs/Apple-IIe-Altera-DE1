-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- disk_card - "cartao" do slot 7: disco ProDOS sobre o cartao SD, e registradores - v1.13
--   $C0F0  W: envia byte (inicia a troca)        R: byte recebido
--   $C0F1  R: bit 7 = ocupado   W: bit 0 = seleciona, bit 1 = rapido
--   $C0F2  R: byte recebido e ja inicia a proxima troca (leitura de blocos)
--   $C0F3  R: disco do drive 1 (bits 2..0) e do drive 2 (bits 6..4)  W: volta a 1 e 2
--   $C0F4  W: LEDs: bit 0 le HD1, 1 grava HD1, 2 le HD2, 3 grava HD2
--   $C0F5  W: numero de imagens na lista (0 a 32)
--   $C0F6  W: imagem (0 a 31)   $C0F7  W: byte da tabela (avanca), 16 por imagem:
--          nome 8+3, opcoes (7 disquete, 6 flash, 5 ordem ProDOS, 4 protegido,
--          2..0 numero do HD), inicio (4 bytes: bloco no cartao ou parte da flash)
--   $C0F8-$C0FC  flash (flash_port)
--   $C0FD  R: bit 7 = partir pelo disquete   W: bit 0 ejeta os do cartao, bit 1 zera o bit 7
--   $C0FE  W: bit 0 = cartao enderecado em blocos (SDHC)
--   $C0FF  W: escolhe pelo programa: bits 4..0 imagem da lista, bit 7 drive (0 = 1)
--   As ROMs $C700 e $C800-$CFFF ficam na flash; $CF00-$CF7F e RAM
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity disk_card is
  port (
    clk : in std_logic;                        -- 14,286 MHz
    reset, frio : in std_logic;                -- frio: partida (liga ou KEY1)
    a : in unsigned(15 downto 0);
    din : in unsigned(7 downto 0);
    we, phase_f : in std_logic;
    dev_sel, io_sel, io_strobe : in std_logic;
    sel1, sel2 : in unsigned(2 downto 0);      -- escolha feita na janela
    boot6 : in std_logic;                      -- ultima escolha do drive 1: disquete
    sel_ini, ejeta, hc : out std_logic;
    esc_we, esc_dr : out std_logic;            -- escolha por $C0FF
    esc_im : out unsigned(4 downto 0);
    nimg : out unsigned(5 downto 0);
    name_we : out std_logic;
    name_a : out unsigned(8 downto 0);
    name_d : out unsigned(7 downto 0);
    rom_q, flash_q : in unsigned(7 downto 0);
    dout : out unsigned(7 downto 0);
    leds : out std_logic_vector(3 downto 0);  -- mesmos bits de $C0F4
    -- cartao SD emprestado ao disquete
    dono, d_cs, d_go : in std_logic;
    d_tx : in unsigned(7 downto 0);
    ocup, livre : out std_logic;
    rx_q : out unsigned(7 downto 0);
    sd_clk, sd_mosi, sd_cs_n : out std_logic;
    sd_miso : in std_logic);
end entity;

architecture rtl of disk_card is
  signal active, fr, hcr : std_logic := '0';
  signal n : unsigned(5 downto 0) := (others => '0');
  signal na : unsigned(8 downto 0) := (others => '0');
  signal wr_reg, nome_wr : std_logic;
  signal spi_wr, spi_start, ram_we, ram_sel : std_logic;
  signal spi_q : unsigned(7 downto 0);
  signal ram_q : std_logic_vector(7 downto 0);
  signal r : unsigned(3 downto 0);
  -- Os LEDs ficam acesos ~70 ms por acesso, senao o olho nao veria.
  type cnt_t is array (0 to 3) of unsigned(19 downto 0);      -- ~70 ms
  signal c : cnt_t := (others => (others => '0'));
begin
  r <= a(3 downto 0);
  -- a ROM $C800 so responde depois de um acesso a pagina $C7xx, ate $CFFF
  process (clk) begin
    if rising_edge(clk) then
      if reset = '1' or a = x"CFFF" then active <= '0';
      elsif io_sel = '1' then active <= '1';
      end if;
    end if;
  end process;

  ram_sel <= '1' when io_strobe = '1' and active = '1' and a(10 downto 7) = "1110" else '0';
  ram_we <= ram_sel and we and phase_f;
  ram : entity work.spram generic map (7, 8, "")
    port map (address => std_logic_vector(a(6 downto 0)), clock => clk,
              data => std_logic_vector(din), wren => ram_we, q => ram_q);

  -- SPI: a escrita e a leitura sequencial valem no fim do ciclo da CPU
  spi_wr <= '1' when dev_sel = '1' and we = '1' and phase_f = '1' and a(3 downto 1) = "000" else '0';
  spi_start <= '1' when dev_sel = '1' and we = '0' and phase_f = '1' and r = x"2" else '0';
  spi : entity work.sd_spi port map (
    clk => clk, reset => reset, wr => spi_wr, start => spi_start, a0 => a(0), din => din, dout => spi_q,
    dono => dono, d_cs => d_cs, d_go => d_go, d_tx => d_tx, ocup => ocup, livre => livre, rx_q => rx_q,
    sd_clk => sd_clk, sd_mosi => sd_mosi, sd_cs_n => sd_cs_n, sd_miso => sd_miso);

  -- Multiplexador de leitura: registradores, RAM do driver e ROM (que vem da flash).
  dout <= spi_q when dev_sel = '1' and (r = x"0" or r = x"1" or r = x"2")
     else "0" & sel2 & "0" & sel1 when dev_sel = '1' and r = x"3"
     else flash_q when dev_sel = '1' and (r = x"B" or r = x"C")
     else (boot6 and fr) & "0000000" when dev_sel = '1' and r = x"D"
     else unsigned(ram_q) when ram_sel = '1'
     else rom_q when io_sel = '1' or (io_strobe = '1' and active = '1')
     else x"FF";

  wr_reg <= dev_sel and we and phase_f;
  process (clk) begin
    if rising_edge(clk) then
      sel_ini <= '0';
      esc_we <= '0';
      ejeta <= '0';
      for i in 0 to 3 loop
        if c(i) /= 0 then c(i) <= c(i) - 1; end if;
        if wr_reg = '1' and r = x"4" and din(i) = '1' then c(i) <= (others => '1'); end if;
      end loop;
      if wr_reg = '1' then
        case r is
          when x"3" => sel_ini <= '1';
          when x"5" => n <= din(5 downto 0);
          when x"D" => ejeta <= din(0); if din(1) = '1' then fr <= '0'; end if;
          when x"F" => esc_we <= '1'; esc_dr <= din(7); esc_im <= din(4 downto 0);
          when x"E" => hcr <= din(0);
          when others => null;
        end case;
      end if;
      -- fr so sobe na partida a frio: o PR#7 manual nunca desvia para o disquete.
      if frio = '1' then fr <= '1'; end if;
      if wr_reg = '1' and r = x"6" then na <= din(4 downto 0) & "0000";
      elsif nome_wr = '1' then na <= na + 1;
      end if;
    end if;
  end process;
  nome_wr <= '1' when wr_reg = '1' and r = x"7" else '0';
  hc <= hcr;
  nimg <= n;
  name_we <= nome_wr;
  name_a <= na;
  name_d <= din;

  pisca : for i in 0 to 3 generate
    leds(i) <= '1' when c(i) /= 0 else '0';
  end generate;
end architecture;

-- disk_card - "cartao" do slot 7: disco ProDOS sobre o cartao SD - v1.06
--   $C0F0  W: envia byte (inicia a troca)        R: byte recebido
--   $C0F1  R: bit 7 = ocupado   W: bit 0 = seleciona, bit 1 = rapido
--   $C0F2  R: byte recebido e ja inicia a proxima troca (leitura de blocos)
--   $C0F3  R: imagem do drive 1 (bits 2..0) e do drive 2 (bits 6..4)
--   $C0F4  W: LEDs: bit 0 le HD1, 1 grava HD1, 2 le HD2, 3 grava HD2
--   $C0F5  W: numero de imagens
--   $C0F6  W: endereco do nome (imagem*16)   $C0F7  W: letra (avanca)
--   $C700  pagina do slot (imagem de $CF00)   $C800-$CFFF ROM; $CF00-$CF7F RAM
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity disk_card is
  port (
    clk : in std_logic;                        -- 14,286 MHz
    reset : in std_logic;
    a : in unsigned(15 downto 0);
    din : in unsigned(7 downto 0);
    we, phase_f : in std_logic;
    dev_sel, io_sel, io_strobe : in std_logic;
    sel1, sel2 : in unsigned(2 downto 0);      -- escolha feita na janela
    nimg : out unsigned(3 downto 0);
    name_we : out std_logic;
    name_a : out unsigned(6 downto 0);
    name_d : out unsigned(5 downto 0);
    dout : out unsigned(7 downto 0);
    leds : out std_logic_vector(3 downto 0);  -- mesmos bits de $C0F4
    sd_clk, sd_mosi, sd_cs_n : out std_logic;
    sd_miso : in std_logic);
end entity;

architecture rtl of disk_card is
  signal active : std_logic := '0';
  signal n : unsigned(3 downto 0) := x"0";
  signal na : unsigned(6 downto 0) := (others => '0');
  signal wr_reg, nome_wr : std_logic;
  signal spi_wr, spi_start, ram_we, ram_sel : std_logic;
  signal spi_q, rom_q : unsigned(7 downto 0);
  signal rom_a : unsigned(10 downto 0);
  signal ram_q : std_logic_vector(7 downto 0);
  type cnt_t is array (0 to 3) of unsigned(19 downto 0);      -- ~70 ms
  signal c : cnt_t := (others => (others => '0'));
begin
  -- a ROM $C800 so responde depois de um acesso a pagina $C7xx, ate $CFFF
  process (clk) begin
    if rising_edge(clk) then
      if reset = '1' or a = x"CFFF" then active <= '0';
      elsif io_sel = '1' then active <= '1';
      end if;
    end if;
  end process;

  rom_a <= "111" & a(7 downto 0) when io_sel = '1' else a(10 downto 0);
  rom : entity work.disk_rom port map (clk => clk, a => rom_a, q => rom_q);

  ram_sel <= '1' when io_strobe = '1' and active = '1' and a(10 downto 7) = "1110" else '0';
  ram_we <= ram_sel and we and phase_f;
  ram : entity work.spram generic map (7, 8, "")
    port map (address => std_logic_vector(a(6 downto 0)), clock => clk,
              data => std_logic_vector(din), wren => ram_we, q => ram_q);

  -- SPI: a escrita e a leitura sequencial valem no fim do ciclo da CPU
  spi_wr <= '1' when dev_sel = '1' and we = '1' and phase_f = '1' and a(3 downto 1) = "000" else '0';
  spi_start <= '1' when dev_sel = '1' and we = '0' and phase_f = '1' and a(3 downto 0) = x"2" else '0';
  spi : entity work.sd_spi port map (
    clk => clk, wr => spi_wr, start => spi_start, a0 => a(0), din => din, dout => spi_q,
    sd_clk => sd_clk, sd_mosi => sd_mosi, sd_cs_n => sd_cs_n, sd_miso => sd_miso);

  dout <= spi_q when dev_sel = '1' and (a(3 downto 0) = x"0" or a(3 downto 0) = x"1"
                                        or a(3 downto 0) = x"2")
     else "0" & sel2 & "0" & sel1 when dev_sel = '1' and a(3 downto 0) = x"3"
     else unsigned(ram_q) when ram_sel = '1'
     else rom_q when io_sel = '1' or (io_strobe = '1' and active = '1')
     else x"FF";

  process (clk) begin
    if rising_edge(clk) then
      for i in 0 to 3 loop
        if c(i) /= 0 then c(i) <= c(i) - 1; end if;
        if dev_sel = '1' and we = '1' and phase_f = '1' and a(3 downto 0) = x"4" and din(i) = '1' then
          c(i) <= (others => '1');
        end if;
      end loop;
    end if;
  end process;
  -- numero de imagens e nomes para a janela
  wr_reg <= dev_sel and we and phase_f;
  nome_wr <= '1' when wr_reg = '1' and a(3 downto 0) = x"7" else '0';
  process (clk) begin
    if rising_edge(clk) then
      if wr_reg = '1' and a(3 downto 0) = x"5" then n <= din(3 downto 0); end if;
      if wr_reg = '1' and a(3 downto 0) = x"6" then na <= din(6 downto 0);
      elsif nome_wr = '1' then na <= na + 1;
      end if;
    end if;
  end process;
  nimg <= n;
  name_we <= nome_wr;
  name_a <= na;
  name_d <= din(5 downto 0);

  pisca : for i in 0 to 3 generate
    leds(i) <= '1' when c(i) /= 0 else '0';
  end generate;
end architecture;

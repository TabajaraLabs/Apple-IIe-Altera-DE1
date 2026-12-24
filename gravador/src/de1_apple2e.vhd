-- Apple //e na Terasic/Altera DE1 (EP2C20F484C7) - v1.06 (disco no slot 7 sobre cartao SD)
-- Nucleo: apple2efpga (S. Edwards / G. Szombathelyi, GPL v3)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity de1_apple2e is
  port (
    CLOCK_50 : in std_logic;
    KEY  : in std_logic_vector(3 downto 0);
    SW   : in std_logic_vector(9 downto 0);
    LEDR : out std_logic_vector(9 downto 0);
    LEDG : out std_logic_vector(7 downto 0);
    HEX0, HEX1, HEX2, HEX3 : out std_logic_vector(6 downto 0);
    PS2_CLK, PS2_DAT : in std_logic;
    UART_RXD : in std_logic;
    UART_TXD : out std_logic;
    VGA_R, VGA_G, VGA_B : out std_logic_vector(3 downto 0);
    VGA_HS, VGA_VS : out std_logic;
    DRAM_ADDR : out std_logic_vector(11 downto 0);
    DRAM_DQ : inout std_logic_vector(15 downto 0);
    DRAM_BA_0, DRAM_BA_1, DRAM_CAS_N, DRAM_RAS_N, DRAM_WE_N, DRAM_CS_N : out std_logic;
    DRAM_CKE, DRAM_CLK, DRAM_LDQM, DRAM_UDQM : out std_logic;
    SRAM_ADDR : out std_logic_vector(17 downto 0);
    SRAM_DQ   : inout std_logic_vector(15 downto 0);
    SRAM_CE_N, SRAM_OE_N, SRAM_WE_N, SRAM_UB_N, SRAM_LB_N : out std_logic;
    I2C_SCLK : out std_logic;
    I2C_SDAT : inout std_logic;
    AUD_ADCLRCK, AUD_DACLRCK, AUD_DACDAT, AUD_XCK : out std_logic;
    AUD_BCLK : inout std_logic;
    AUD_ADCDAT : in std_logic;
    FL_ADDR : out std_logic_vector(21 downto 0);
    FL_DQ : inout std_logic_vector(7 downto 0);
    FL_CE_N, FL_OE_N, FL_WE_N, FL_RST_N : out std_logic;
    SD_CLK, SD_CMD, SD_DAT3 : out std_logic;   -- CMD = MOSI, DAT3 = CS
    SD_DAT : in std_logic);                    -- MISO
end entity;

architecture rtl of de1_apple2e is
  signal pll_clk : std_logic_vector(5 downto 0);
  signal inclk   : std_logic_vector(1 downto 0);
  signal CLK_28M, CLK_14M, CLK_2M, locked : std_logic;

  signal flash_clk : unsigned(22 downto 0) := (others => '0');
  signal power_on_reset : std_logic := '1';
  signal reset, cold : std_logic;
  signal rst50 : std_logic_vector(1 downto 0) := "11";  -- reset no relogio de 50 MHz
  signal key_s : std_logic_vector(3 downto 0) := "1111";

  signal K : unsigned(7 downto 0);
  signal io_sel : std_logic_vector(7 downto 0);
  signal io_stb : std_logic;
  signal disk_led : std_logic_vector(3 downto 0);
  signal read_key, akd, open_apple, closed_apple : std_logic;
  signal GAMEPORT : std_logic_vector(7 downto 0);
  signal pdl_strobe, joyx, joyy : std_logic;

  signal ram_addr : unsigned(15 downto 0);
  signal D : unsigned(7 downto 0);
  signal aux, ram_we, we_q, phase_f, speaker : std_logic;
  signal AN : std_logic_vector(3 downto 0);

  signal VIDEO, COLOR_LINE, color_ctl, HBL, VBL : std_logic;
  signal r, g, b : unsigned(7 downto 0);
  signal hs15, vs15, blank : std_logic;
  signal rgb15, rgb31 : std_logic_vector(11 downto 0);
  signal video15 : std_logic_vector(11 downto 0);
  signal phase_r, ext_req, ext_we : std_logic;
  signal ext_addr : unsigned(22 downto 0);
  signal ext_q : unsigned(7 downto 0);
  signal dram_ba : std_logic_vector(1 downto 0);
  signal menu_pause, menu_take, key_reads, name_we : std_logic;
  signal sel1, sel2 : unsigned(2 downto 0);
  signal nimg : unsigned(3 downto 0);
  signal name_a : unsigned(6 downto 0);
  signal name_d : unsigned(5 downto 0);

  -- digito (imagem+1) no display de 7 segmentos, ativo em 0
  function hex7(n : unsigned(2 downto 0)) return std_logic_vector is
  begin
    case to_integer(n) is
      when 0 => return "1111001";
      when 1 => return "0100100";
      when 2 => return "0110000";
      when 3 => return "0011001";
      when 4 => return "0010010";
      when 5 => return "0000010";
      when 6 => return "1111000";
      when others => return "0000000";
    end case;
  end function;
  signal audio : unsigned(15 downto 0);
  signal fp_q, fp_fd, fp_fq, disk7_do : unsigned(7 downto 0);
  signal fp_req, fp_we, fp_ack : std_logic;
  signal fp_fa : unsigned(21 downto 0);

  -- cartao SD (slot 7, $C0F0)
  signal dev_sel : std_logic_vector(7 downto 0);
  signal cpu_we_s : std_logic;
  signal pd_in, disk_do, mb_do, ap_do : unsigned(7 downto 0);
  signal dm_vai, ap_ocupada, ap_dono, ap_esc, ap_we_n, ap_alto : std_logic;
  signal ap_a : std_logic_vector(17 downto 0);
  signal ap_ram_do : std_logic_vector(7 downto 0);
  signal mb_irq_n, aud_req : std_logic;
  signal mb_l, mb_r : unsigned(9 downto 0);
  signal fala_l, fala_r : signed(15 downto 0);
  signal aud_l, aud_r : unsigned(15 downto 0);
  signal cpu_addr : unsigned(15 downto 0);

  -- depuracao pela RS-232
  signal phi0, ps2_new, ps2_d : std_logic;
  signal K_apple : unsigned(7 downto 0);
  signal dbg_regs : std_logic_vector(63 downto 0);
  signal dbg_sw, sram_do : std_logic_vector(15 downto 0);
  signal dm_cyc, dm_we, dm_wr, dk_use, dk_pend, dbg_reset, dbg_cold : std_logic;
  signal dm_addr : std_logic_vector(16 downto 0);
  signal dm_dout : std_logic_vector(7 downto 0);
  signal dk_code : std_logic_vector(6 downto 0);

  -- so os parametros usados (o pacote altera_mf passa parametros de teste)
  component altpll
    generic (
      operation_mode, intended_device_family : string;
      inclk0_input_frequency : natural;
      clk0_multiply_by, clk0_divide_by : natural;
      clk1_multiply_by, clk1_divide_by : natural;
      clk2_multiply_by, clk2_divide_by : natural;
      clk2_phase_shift : string);
    port (
      inclk  : in  std_logic_vector(1 downto 0);
      clk    : out std_logic_vector(5 downto 0);
      locked : out std_logic);
  end component;
begin
  -- PLL: 50 MHz x 4/7 = 28,571 MHz e x 2/7 = 14,286 MHz (-0,23% do NTSC)
  inclk <= '0' & CLOCK_50;
  pll : altpll
    generic map (
      operation_mode => "NORMAL", inclk0_input_frequency => 20000,
      clk0_multiply_by => 4, clk0_divide_by => 7,
      clk1_multiply_by => 2, clk1_divide_by => 7,
      -- relogio da SDRAM, adiantado 3 ns (como nos exemplos da DE1)
      clk2_multiply_by => 2, clk2_divide_by => 7, clk2_phase_shift => "-3000",
      intended_device_family => "Cyclone II")
    port map (inclk => inclk, clk => pll_clk, locked => locked);
  CLK_28M <= pll_clk(0);
  CLK_14M <= pll_clk(1);

  -- KEY0 = Reset (Ctrl-Reset)   KEY1 = partida a frio (reboot)
  -- KEY3 e KEY2: janela de troca de disco dos drives 1 e 2
  liga : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      key_s <= KEY;
      if locked = '0' or key_s(1) = '0' or dbg_cold = '1' then
        power_on_reset <= '1';
        flash_clk <= (others => '0');
      else
        if flash_clk(22) = '1' then power_on_reset <= '0'; end if;
        flash_clk <= flash_clk + 1;
      end if;
      reset <= (not key_s(0)) or power_on_reset or dbg_reset;
    end if;
  end process;
  cold <= (not key_s(1)) or dbg_cold;

  -- Paddles fixos no centro (sem joystick analogico nesta versao)
  paddles : process (CLK_14M)
    variable c : integer range 0 to 2800 := 0;
    variable d2m : std_logic;
  begin
    if rising_edge(CLK_14M) then
      if d2m = '0' and CLK_2M = '1' then
        if pdl_strobe = '1' then c := 2800;
        elsif c /= 0 then c := c - 1;
        end if;
        if c /= 0 then joyx <= '1'; else joyx <= '0'; end if;
      end if;
      d2m := CLK_2M;
    end if;
  end process;
  joyy <= joyx;

  GAMEPORT <= "00" & joyy & joyx & "0"
              & closed_apple
              & open_apple
              & '0';                           -- cassete (a RS-232 e da depuracao)

  core : entity work.apple2 port map (
    CLK_14M => CLK_14M, pause => menu_pause,
    ext_req => ext_req, ext_we => ext_we, ext_addr => ext_addr, ext_q => ext_q, PALMODE => '0', CLK_2M => CLK_2M,
    PHASE_ZERO => phi0, PHASE_ZERO_R => phase_r, PHASE_ZERO_F => phase_f,
    FLASH_CLK => flash_clk(22), reset => reset, cpu => '1',
    ADDR => cpu_addr, ram_addr => ram_addr, D => D,
    ram_do => unsigned(SRAM_DQ), aux => aux,
    PD => pd_in, CPU_WE => cpu_we_s, IRQ_n => mb_irq_n, NMI_n => '1', ram_we => ram_we,
    VIDEO => VIDEO, COLOR_LINE => COLOR_LINE, HBL => HBL, VBL => VBL,
    K => K_apple, KEYSTROBE => read_key, AKD => akd, AN => AN,
    GAMEPORT => GAMEPORT, PDL_STROBE => pdl_strobe, STB => open,
    IO_SELECT => io_sel, DEVICE_SELECT => dev_sel, IO_STROBE => io_stb,
    pcDebugOut => open, opcodeDebugOut => open, speaker => speaker,
    dbg_regs => dbg_regs, dbg_sw => dbg_sw);

  -- RamWorks III de 8 MB na SDRAM
  ram3 : entity work.sdram_aux port map (
    clk => CLK_14M, clk_ram => pll_clk(2), rstn => locked, phase_r => phase_r, phase_f => phase_f,
    req => ext_req, we => ext_we, addr => ext_addr, din => D, dout => ext_q,
    dram_addr => DRAM_ADDR, dram_ba => dram_ba, dram_cs_n => DRAM_CS_N,
    dram_ras_n => DRAM_RAS_N, dram_cas_n => DRAM_CAS_N, dram_we_n => DRAM_WE_N,
    dram_cke => DRAM_CKE, dram_clk => DRAM_CLK, dram_ldqm => DRAM_LDQM,
    dram_udqm => DRAM_UDQM, dram_dq => DRAM_DQ);
  DRAM_BA_0 <= dram_ba(0);
  DRAM_BA_1 <= dram_ba(1);

  -- Mockingboard no slot 4, com fala
  mb : entity work.mockingboard port map (
    clk => CLK_14M, phase_r => phase_r, phase_f => phase_f, reset => reset,
    a => cpu_addr, din => D, we => cpu_we_s, io_sel => io_sel(4), dout => mb_do,
    irq_n => mb_irq_n, audio_l => mb_l, audio_r => mb_r,
    fala_l => fala_l, fala_r => fala_r);
  pd_in <= mb_do when io_sel(4) = '1' else
           ap_do when io_sel(5) = '1' or dev_sel(5) = '1' else disk_do;

  -- Appli-Card (Z80, CP/M) no slot 5; memoria: 384 KB livres da SRAM
  ap_ocupada <= ram_we or dm_vai or dm_cyc;
  appli : entity work.appli_card port map (
    clk => CLK_14M, reset => reset, phase_r => phase_r, phase_f => phase_f, phi0 => phi0,
    a => cpu_addr, din => D, we => cpu_we_s, dev_sel => dev_sel(5), dout => ap_do,
    ocupada => ap_ocupada, dono => ap_dono, escreve => ap_esc, we_n => ap_we_n,
    ram_a => ap_a, ram_alto => ap_alto, ram_do => ap_ram_do, ram_di => SRAM_DQ);

  -- acesso a flash por $C0F8-$C0FC (so para gravar)
  disk_do <= fp_q when dev_sel(7) = '1' and (cpu_addr(3 downto 0) = x"B" or cpu_addr(3 downto 0) = x"C") else disk7_do;
  fport : entity work.flash_port port map (
    clk => CLK_14M, phase_f => phase_f, dev_sel => dev_sel(7), cpu_we => cpu_we_s, a => cpu_addr(3 downto 0),
    din => D, dout => fp_q, req => fp_req, we => fp_we, fa => fp_fa, fd => fp_fd, fq => fp_fq, ack => fp_ack);
  flash : entity work.flash_ctl port map (
    clk => CLK_14M, phase_f => phase_f, rom_a => (others => '0'), rom_q => open,
    req => fp_req, we => fp_we, a => fp_fa, d => fp_fd, q => fp_fq, ack => fp_ack,
    fl_addr => FL_ADDR, fl_dq => FL_DQ, fl_ce_n => FL_CE_N, fl_oe_n => FL_OE_N, fl_we_n => FL_WE_N, fl_rst_n => FL_RST_N);

  -- Cartao de disco no slot 7 (cartao SD)
  disco : entity work.disk_card port map (
    clk => CLK_14M, reset => reset, a => cpu_addr, din => D, we => cpu_we_s, phase_f => phase_f,
    dev_sel => dev_sel(7), io_sel => io_sel(7), io_strobe => io_stb, sel1 => sel1, sel2 => sel2, nimg => nimg,
    name_we => name_we, name_a => name_a, name_d => name_d,
    dout => disk7_do, leds => disk_led,
    sd_clk => SD_CLK, sd_mosi => SD_CMD, sd_cs_n => SD_DAT3, sd_miso => SD_DAT);

  -- SRAM 256K x 16: byte baixo = RAM principal, byte alto = RAM auxiliar.
  -- Na partida a frio grava 0 em $3F4 (invalida o byte de "power-up").
  SRAM_CE_N <= '0';
  SRAM_ADDR <= "00" & x"03F4" when cold = '1'
               else ap_a when ap_dono = '1'
               else "00" & dm_addr(15 downto 0) when dm_cyc = '1'
               else "00" & std_logic_vector(ram_addr);
  sram_do <= x"0000" when cold = '1'
             else ap_ram_do & ap_ram_do when ap_dono = '1'
             else dm_dout & dm_dout when dm_cyc = '1'
             else std_logic_vector(D) & std_logic_vector(D);
  SRAM_DQ <= sram_do when cold = '1' or (ap_dono = '1' and ap_esc = '1') or (dm_cyc = '1' and dm_wr = '1')
                          or (dm_cyc = '0' and ram_we = '1')
             else (others => 'Z');
  we_reg : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then we_q <= ram_we or cold; end if;
  end process;
  -- WE sobe um ciclo antes de o endereco mudar
  SRAM_WE_N <= ap_we_n and not ((we_q and (cold or (ram_we and not phase_f))) or (dm_we and not cold));
  SRAM_OE_N <= '1' when cold = '1' or (ap_dono = '1' and ap_esc = '1') or (dm_cyc = '1' and dm_wr = '1') or (dm_cyc = '0' and ram_we = '1')
               else '0';
  SRAM_LB_N <= '0' when cold = '1' else (ap_esc and ap_alto) when ap_dono = '1' else dm_addr(16) when dm_cyc = '1'
               else '0' when ram_we = '0' else aux;
  SRAM_UB_N <= '1' when cold = '1' else (ap_esc and not ap_alto) when ap_dono = '1' else not dm_addr(16) when dm_cyc = '1' and dm_wr = '1'
               else '0' when dm_cyc = '1' or ram_we = '0' else not aux;

  -- Depuracao pela RS-232 (115200 8N1)
  dbg : entity work.dbg_serial port map (
    clk => CLK_14M, rstn => locked, rxd => UART_RXD, txd => UART_TXD,
    phi0 => phi0, cpu_we => ram_we, mem_cyc => dm_cyc, mem_vai => dm_vai, mem_we => dm_we, mem_wr => dm_wr,
    mem_addr => dm_addr, mem_dout => dm_dout, mem_din => SRAM_DQ,
    regs => dbg_regs, sw => dbg_sw,
    key_read => key_reads, key_new => ps2_new, key_code => dk_code,
    key_use => dk_use, key_pend => dk_pend, do_reset => dbg_reset, do_cold => dbg_cold);

  -- tecla: a do depurador vale ate chegar uma nova do PS/2
  K_apple <= unsigned(dk_pend & dk_code) when dk_use = '1' else K;
  ps2_det : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then ps2_d <= K(7); end if;
  end process;
  ps2_new <= K(7) and not ps2_d;

  -- Video. SW1..0: 00 cor, 01 P&B, 10 verde, 11 ambar. SW3..2: paleta
  color_ctl <= COLOR_LINE and not (SW(0) or SW(1));
  tv : entity work.tv_controller port map (
    clk_14m => CLK_14M, VIDEO => VIDEO, COLOR_LINE => color_ctl,
    SCREEN_MODE => SW(1 downto 0), COLOR_PALETTE => SW(3 downto 2),
    HBL => HBL, VBL => VBL, VGA_CLK => open, VGA_HS => hs15, VGA_VS => vs15,
    VGA_BLANK => blank, VGA_R => r, VGA_G => g, VGA_B => b);
  video15 <= (others => '0') when blank = '1'
           else std_logic_vector(r(7 downto 4) & g(7 downto 4) & b(7 downto 4));
  -- janela de escolha das imagens (KEY3 = drive 1, KEY2 = drive 2)
  key_reads <= read_key or menu_take;
  menu : entity work.disk_menu port map (
    clk => CLK_14M, reset => reset, btn1 => key_s(3), btn2 => key_s(2),
    key => K_apple, key_take => menu_take, nimg => nimg,
    name_we => name_we, name_a => name_a, name_d => name_d,
    sel1 => sel1, sel2 => sel2, pause => menu_pause,
    blank => blank, vs => vs15, rgb_in => video15, rgb_out => rgb15);

  sd : entity work.scandoubler_de1 port map (
    clk_14m => CLK_14M, clk_28m => CLK_28M, hs_in => hs15, rgb_in => rgb15,
    hs_out => VGA_HS, rgb_out => rgb31);
  VGA_R <= rgb31(11 downto 8);
  VGA_G <= rgb31(7 downto 4);
  VGA_B <= rgb31(3 downto 0);
  VGA_VS <= vs15;

  kbd : entity work.keyboard port map (
    PS2_Clk => PS2_CLK, PS2_Data => PS2_DAT, CLK_14M => CLK_14M,
    reads => key_reads, reset => reset, akd => akd, K => K,
    open_apple => open_apple, closed_apple => closed_apple);

  -- Audio pelo codec WM8731 (saida LINE OUT)
  -- volume em SW5..SW4: 00 alto, 01 medio, 10 baixo, 11 mudo
  -- no alto (padrao) a onda usa a escala inteira (complemento de 2)
  mix : entity work.audio_mix port map (
    clk => CLK_14M, frame => aud_req, vol => SW(5 downto 4), speaker => speaker,
    psg_l => mb_l, psg_r => mb_r, fala_l => fala_l, fala_r => fala_r, out_l => aud_l, out_r => aud_r);
  sinc50 : process (CLOCK_50)
  begin
    if rising_edge(CLOCK_50) then rst50 <= rst50(0) & reset; end if;
  end process;
  i2c : entity work.i2c_controller port map (
    CLK => CLOCK_50, SCLK => I2C_SCLK, SDAT => I2C_SDAT, reset => rst50(1));
  codec : entity work.wm8731_audio port map (
    clk => CLK_14M, reset => reset, audio_request => aud_req, data_l => aud_l, data_r => aud_r,
    AUD_ADCLRCK => AUD_ADCLRCK, AUD_ADCDAT => AUD_ADCDAT,
    AUD_DACLRCK => AUD_DACLRCK, AUD_DACDAT => AUD_DACDAT, AUD_BCLK => AUD_BCLK);
  AUD_XCK <= CLK_14M;

  -- Indicadores
  LEDR <= SW;
  -- Um par de LEDs verdes sobre cada botao (leitura, gravacao):
  -- LEDG7..6 drive 1 (sobre o KEY3), LEDG5..4 drive 2 (sobre o KEY2)
  LEDG <= disk_led(0) & disk_led(1) & disk_led(2) & disk_led(3) & "0000";
  -- HEX3 = imagem no drive 1, HEX1 = imagem no drive 2 (1 a 8)
  HEX3 <= hex7(sel1) when nimg /= 0 else "0111111";   --  -- A
  HEX2 <= "1111111";   --  -- 2
  HEX1 <= hex7(sel2) when nimg /= 0 else "0111111";   --  -- E
  HEX0 <= "1111111";   --  -- 6 (v1.06)
end architecture;

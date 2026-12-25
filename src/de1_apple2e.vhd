-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- Apple //e na Terasic/Altera DE1 (EP2C20F484C7) - v1.18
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
    -- ESP-01 (Uthernet II), nos pinos 1, 2, 3 e 6 do GPIO_0
    ESP_RXD : out std_logic;                   -- entrada do ESP
    ESP_TXD : in std_logic;                    -- saida do ESP
    ESP_IO0, ESP_RST_N : out std_logic;        -- dreno aberto; IO0 em 0 no reset = gravacao
    -- resto da placa de expansao no GPIO_0: mouse PS/2, impressora e joystick
    MOUSE_CLK, MOUSE_DAT : inout std_logic;
    PRN_D : out std_logic_vector(7 downto 0);
    PRN_STB_N : out std_logic;
    PRN_ACK_N, PRN_BUSY, PRN_PE, PRN_SEL : in std_logic;
    PDL_TRIG_N : out std_logic;
    PDL : in std_logic_vector(3 downto 0);
    PB : in std_logic_vector(2 downto 0);
    ANU : out std_logic_vector(3 downto 0);
    C040_N : out std_logic;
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
  signal pdl_strobe, stb_i : std_logic;
  signal jpdl : std_logic_vector(3 downto 0);
  signal jpb : std_logic_vector(2 downto 0);
  -- slots 1, 2 e mouse
  signal ss_do, gr_do, mo_do : unsigned(7 downto 0);
  signal ss_irq_n, ss_tx, ss_porta, ss_rs, sw7, ss_rx, db_rx, db_tx, mo_irq_n, irq_n : std_logic;
  signal mo_sel, ap_sel, mo_novo, mo_bot, mo_coe, mo_doe, c8_gr, c8_7 : std_logic;
  signal mo_dx, mo_dy : signed(8 downto 0);
  signal gr_bk : unsigned(3 downto 0);
  -- ESP-01
  signal e_sck, e_cs_n, e_mosi, e_miso, e_tx, sw8, sw8_ok, grava, grava_d : std_logic := '0';
  signal e_rst : unsigned(20 downto 0) := (others => '1');     -- 147 ms de reset
  signal sw7_ok : std_logic := '0';                -- SW7 so vale depois de passar por 0
  signal c8_dono : natural range 0 to 7 := 0;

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
  signal nimg : unsigned(5 downto 0);
  signal name_a : unsigned(8 downto 0);
  signal name_d : unsigned(7 downto 0);

  -- digito no display de 7 segmentos, ativo em 0
  function hex7(n : integer) return std_logic_vector is
  begin
    case n is
      when 0 => return "1000000";
      when 1 => return "1111001";
      when 2 => return "0100100";
      when 3 => return "0110000";
      when 4 => return "0011001";
      when 5 => return "0010010";
      when 6 => return "0000010";
      when 7 => return "1111000";
      when 8 => return "0000000";
      when others => return "0010000";
    end case;
  end function;

  -- flash: ROMs e discos
  -- Uthernet II (slot 3) e cassete
  signal ut_do, ut_bd, ut_bq : unsigned(7 downto 0);
  signal ut_req, ut_we, ut_breq, ut_bwe, ut_back, ut_pausa, k7_in, k7_out, m_req, m_we : std_logic;
  signal ut_a, ut_ba : unsigned(14 downto 0);
  signal m_addr : unsigned(22 downto 0);
  -- aceleracao
  signal sw6, sram_ok, rom_ok, novo, rap_usa, rap_wr, rap_we_n, ap_grava, we_dir : std_logic := '0';
  signal rom_sel, parado, pausa, fd_pausa : std_logic;
  signal rom_q, fp_q, fp_fd, fl_q : unsigned(7 downto 0);
  signal rom_a, fp_a, ff_a, fl_a : unsigned(21 downto 0);
  signal fp_req, fp_we, fp_ack, ff_req, fl_req, fl_we, fl_ack : std_logic;
  -- disquete (slot 6)
  signal fd_do, fd_tx, sd_rx, tab_q : unsigned(7 downto 0);
  signal fd_troca, fd_drive, fd_ejeta, fd_uso, fd_cs, fd_go, fd_gira : std_logic;
  signal fd_img : unsigned(4 downto 0);
  signal fd_tem : std_logic_vector(1 downto 0);
  signal fd_ta : unsigned(8 downto 0);
  signal sd_livre, sd_ocup, sd_hc, sel_ini, boot6, esc_we, esc_dr : std_logic;
  signal esc_im : unsigned(4 downto 0);
  signal fd_led : std_logic_vector(3 downto 0);
  signal tr1, tr2 : unsigned(5 downto 0);

  signal audio : unsigned(15 downto 0);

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
  -- Tudo trabalha a 14,3 MHz (o relogio mestre do Apple).  Os 28,6 MHz so servem para
  -- dobrar as linhas do video.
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
      sw6 <= SW(6);
      sw7 <= SW(7);
      sw8 <= SW(8);
      if locked = '0' then sw8_ok <= '0'; elsif sw8 = '0' then sw8_ok <= '1'; end if;
      if locked = '0' then sw7_ok <= '0'; elsif sw7 = '0' then sw7_ok <= '1'; end if;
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
  -- ao ligar tambem: a SRAM vem com lixo
  cold <= power_on_reset;

  -- Joystick do IIe: 558 na placa de expansao (sem ela, centro)
  joy : entity work.joystick port map (
    clk => CLK_14M, clk_2m => CLK_2M, strobe => pdl_strobe, pdl_i => PDL, pb_i => PB,
    pdl => jpdl, pb => jpb, gatilho_n => PDL_TRIG_N);
  anun : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then ANU <= AN; C040_N <= not stb_i; end if;
  end process;

  -- Entradas de jogos, na ordem dos enderecos $C067 a $C060.
  GAMEPORT <= jpdl & jpb(2)
              & (closed_apple or jpb(1))
              & (open_apple or jpb(0))
              & k7_in;                         -- cassete (LINE IN)

  -- O Apple IIe: processador, MMU, IOU, video e temporizacao.  O resto sao os cartoes.
  core : entity work.apple2 port map (
    CLK_14M => CLK_14M, pause => pausa, parado => parado, rom_sel => rom_sel, rom_d => rom_q,
    turbo => sw6, frio => cold, lento_ext => fd_gira, sram_ok => sram_ok, rom_ok => rom_ok, novo => novo,
    rap_usa => rap_usa, rap_wr => rap_wr, rap_we_n => rap_we_n,
    ext_req => ext_req, ext_we => ext_we, ext_addr => ext_addr, ext_q => ext_q, PALMODE => '0', CLK_2M => CLK_2M,
    PHASE_ZERO => phi0, PHASE_ZERO_R => phase_r, PHASE_ZERO_F => phase_f,
    FLASH_CLK => flash_clk(22), reset => reset, cpu => '1',
    ADDR => cpu_addr, ram_addr => ram_addr, D => D,
    ram_do => unsigned(SRAM_DQ), aux => aux,
    PD => pd_in, CPU_WE => cpu_we_s, IRQ_n => irq_n, NMI_n => '1', ram_we => ram_we,
    VIDEO => VIDEO, COLOR_LINE => COLOR_LINE, HBL => HBL, VBL => VBL,
    K => K_apple, KEYSTROBE => read_key, AKD => akd, AN => AN,
    GAMEPORT => GAMEPORT, PDL_STROBE => pdl_strobe, STB => stb_i,
    IO_SELECT => io_sel, DEVICE_SELECT => dev_sel, IO_STROBE => io_stb,
    pcDebugOut => open, opcodeDebugOut => open, speaker => speaker, k7 => k7_out,
    dbg_regs => dbg_regs, dbg_sw => dbg_sw);

  -- RamWorks III de 8 MB na SDRAM
  ram3 : entity work.sdram_aux port map (
    clk => CLK_14M, clk_ram => pll_clk(2), rstn => locked, phase_r => phase_r, phase_f => phase_f,
    req => m_req, we => m_we, addr => m_addr, din => D, dout => ext_q,
    b_req => ut_breq, b_we => ut_bwe, b_a => ut_ba, b_d => ut_bd, b_q => ut_bq, b_ack => ut_back,
    dram_addr => DRAM_ADDR, dram_ba => dram_ba, dram_cs_n => DRAM_CS_N,
    dram_ras_n => DRAM_RAS_N, dram_cas_n => DRAM_CAS_N, dram_we_n => DRAM_WE_N,
    dram_cke => DRAM_CKE, dram_clk => DRAM_CLK, dram_ldqm => DRAM_LDQM,
    dram_udqm => DRAM_UDQM, dram_dq => DRAM_DQ);
  DRAM_BA_0 <= dram_ba(0);
  DRAM_BA_1 <= dram_ba(1);

  -- A SDRAM serve a RamWorks e a Uthernet; os enderecos nunca coincidem.
  m_req <= ext_req or ut_req;
  m_we <= ut_we when ut_req = '1' else ext_we;
  m_addr <= "00000000" & ut_a when ut_req = '1' else ext_addr;

  -- Uthernet II no slot 3 (convive com as 80 colunas: so usa $C0B4-$C0B7)
  uther : entity work.uthernet port map (
    clk => CLK_14M, rstn => locked, reset => reset, phase_f => phase_f,
    a => cpu_addr(3 downto 0), din => D, we => cpu_we_s, dev_sel => dev_sel(3), dout => ut_do, pausa => ut_pausa,
    m_req => ut_req, m_we => ut_we, m_a => ut_a, m_q => ext_q,
    b_req => ut_breq, b_we => ut_bwe, b_a => ut_ba, b_d => ut_bd, b_q => ut_bq, b_ack => ut_back,
    sck => e_sck, cs_n => e_cs_n, mosi => e_mosi, miso => e_miso, aviso => open);
  esp : entity work.esp_uart port map (
    clk => CLK_14M, rstn => locked, rxd => ESP_TXD, txd => e_tx,
    sck => e_sck, cs_n => e_cs_n, mosi => e_mosi, miso => e_miso);

  -- Gravacao do ESP-01 pela RS-232 da DE1: com SW8 para cima (depois de passar por
  -- baixo) a FPGA liga a RS-232 nele e o reinicia com IO0 em 0, que o poe no modo de
  -- gravacao.  Ao baixar a chave, outro reset e ele parte normalmente.
  grava <= sw8 and sw8_ok;
  grava_esp : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      grava_d <= grava;
      if grava /= grava_d or locked = '0' then e_rst <= (others => '1');
      elsif e_rst /= 0 then e_rst <= e_rst - 1;
      end if;
    end if;
  end process;
  ESP_RST_N <= '0' when e_rst /= 0 else 'Z';
  ESP_IO0 <= '0' when grava_d = '1' else 'Z';
  ESP_RXD <= UART_RXD when grava_d = '1' else e_tx;

  -- Mockingboard no slot 4, com fala
  mb : entity work.mockingboard port map (
    clk => CLK_14M, phase_r => phase_r, phase_f => phase_f, reset => reset,
    a => cpu_addr, din => D, we => cpu_we_s, io_sel => io_sel(4), dout => mb_do,
    irq_n => mb_irq_n, audio_l => mb_l, audio_r => mb_r,
    fala_l => fala_l, fala_r => fala_r);
  -- Uma so linha de interrupcao, como no barramento do Apple.
  irq_n <= mb_irq_n and ss_irq_n and mo_irq_n;

  -- $C800-$CFFF e do ultimo slot cuja pagina $Cnxx foi usada, ate $CFFF
  dono_c8 : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if reset = '1' or cpu_addr = x"CFFF" then c8_dono <= 0;
      else
        for i in 1 to 7 loop
          if io_sel(i) = '1' then c8_dono <= i; end if;
        end loop;
      end if;
    end if;
  end process;
  c8_gr <= io_stb when c8_dono = 2 else '0';
  c8_7 <= io_stb when c8_dono = 7 else '0';
  pd_in <= mb_do when io_sel(4) = '1' else
           ap_do when ap_sel = '1' else
           mo_do when mo_sel = '1' else
           ut_do when dev_sel(3) = '1' else
           ss_do when dev_sel(1) = '1' else
           gr_do when dev_sel(2) = '1' or c8_gr = '1' else
           fd_do when dev_sel(6) = '1' else
           disk_do when dev_sel(7) = '1' or io_sel(7) = '1' or c8_7 = '1' else rom_q;

  -- Super Serial Card no slot 1.  A RS-232 da placa e do depurador; com SW7 = 1
  -- (ou $C09F bit 1) passa a ser da Super Serial.
  ss_rs <= (sw7 and sw7_ok) or ss_porta;
  ss_rx <= UART_RXD or not ss_rs or grava_d;
  db_rx <= UART_RXD or ss_rs or grava_d;
  UART_TXD <= ESP_TXD when grava_d = '1' else ss_tx when ss_rs = '1' else db_tx;
  super : entity work.ssc port map (
    clk => CLK_14M, reset => reset, phase_f => phase_f, a => cpu_addr(3 downto 0), din => D, we => cpu_we_s,
    dev_sel => dev_sel(1), dout => ss_do, irq_n => ss_irq_n, rxd => ss_rx, txd => ss_tx, porta => ss_porta);

  -- Pro Grappler no slot 2
  prn : entity work.grappler port map (
    clk => CLK_14M, reset => reset, phase_f => phase_f, a => cpu_addr(10 downto 0), din => D, we => cpu_we_s,
    dev_sel => dev_sel(2), c8_sel => c8_gr, rom_q => rom_q, dout => gr_do, banco => gr_bk,
    p_d => PRN_D, p_stb_n => PRN_STB_N, p_ack_n => PRN_ACK_N, p_busy => PRN_BUSY, p_pe => PRN_PE, p_sel => PRN_SEL);

  -- Mouse: divide o slot 5 com a Appli-Card ($C0D0-7 Appli-Card, $C0D8-F mouse)
  ap_sel <= dev_sel(5) and not cpu_addr(3);
  mo_sel <= dev_sel(5) and cpu_addr(3);
  MOUSE_CLK <= '0' when mo_coe = '1' else 'Z';
  MOUSE_DAT <= '0' when mo_doe = '1' else 'Z';
  ps2m : entity work.mouse_ps2 port map (
    clk => CLK_14M, rstn => locked, clk_i => MOUSE_CLK, dat_i => MOUSE_DAT, clk_oe => mo_coe, dat_oe => mo_doe,
    novo => mo_novo, botao => mo_bot, dx => mo_dx, dy => mo_dy);
  rato : entity work.mouse_card port map (
    clk => CLK_14M, reset => reset, phase_f => phase_f, vbl => VBL, a => cpu_addr(2 downto 0), din => D, we => cpu_we_s,
    sel => mo_sel, dout => mo_do, irq_n => mo_irq_n, novo => mo_novo, botao => mo_bot, dx => mo_dx, dy => mo_dy);

  -- Appli-Card (Z80, CP/M) no slot 5; memoria: 384 KB livres da SRAM
  ap_ocupada <= ram_we or dm_vai or dm_cyc;
  appli : entity work.appli_card port map (
    clk => CLK_14M, reset => reset, phase_r => phase_r, phase_f => phase_f, phi0 => phi0,
    a => cpu_addr, din => D, we => cpu_we_s, dev_sel => ap_sel, dout => ap_do,
    cede => rap_usa, gravando => ap_grava, ocupada => ap_ocupada, dono => ap_dono, escreve => ap_esc, we_n => ap_we_n,
    ram_a => ap_a, ram_alto => ap_alto, ram_do => ap_ram_do, ram_di => SRAM_DQ);

  -- Flash de 4 MB: ROMs do Apple e dos slots, e discos
  --   000000 ROM $C000-$FFFF   004n00 pagina do slot n   005800 ROM $C800 do slot 7
  --   010000 Pro Grappler (16 x 2 KB)   018000 ROM $C800 da Super Serial   018800 do mouse
  --   006000 programa de partida   008000 lista dos discos   n x 040000 disco n
  -- Traduz o endereco do Apple para o lugar da ROM na flash.
  rom_a <= "00000000" & cpu_addr(13 downto 0) when rom_sel = '1'
           else "0000010" & gr_bk & cpu_addr(10 downto 0) when c8_gr = '1'
           else "00000110000" & cpu_addr(10 downto 0) when io_stb = '1' and c8_dono = 1
           else "00000110001" & cpu_addr(10 downto 0) when io_stb = '1' and c8_dono = 5
           else "00000001" & "0" & io_stb & cpu_addr(11 downto 0);
  fl_req <= ff_req when fd_uso = '1' else fp_req;
  fl_we <= fp_we and not fd_uso;
  fl_a <= ff_a when fd_uso = '1' else fp_a;
  fp_ack <= fl_ack and not fd_uso;
  flash : entity work.flash_ctl port map (
    clk => CLK_14M, phase_f => phase_f, rom_a => rom_a, rom_q => rom_q, novo => novo, rom_ok => rom_ok,
    req => fl_req, we => fl_we, a => fl_a, d => fp_fd, q => fl_q, ack => fl_ack,
    fl_addr => FL_ADDR, fl_dq => FL_DQ, fl_ce_n => FL_CE_N, fl_oe_n => FL_OE_N,
    fl_we_n => FL_WE_N, fl_rst_n => FL_RST_N);
  fport : entity work.flash_port port map (
    clk => CLK_14M, phase_f => phase_f, dev_sel => dev_sel(7), cpu_we => cpu_we_s, a => cpu_addr(3 downto 0),
    din => D, dout => fp_q, req => fp_req, we => fp_we, fa => fp_a, fd => fp_fd, fq => fl_q, ack => fp_ack);

  -- Disk II no slot 6
  floppy : entity work.floppy port map (
    clk => CLK_14M, rstn => locked, reset => reset, phase_f => phase_f, parado => parado,
    a => cpu_addr(3 downto 0), din => D, we => cpu_we_s, dev_sel => dev_sel(6), dout => fd_do, pausa => fd_pausa,
    troca => fd_troca, tdrive => fd_drive, timg => fd_img, ejeta => fd_ejeta, tem_disco => fd_tem,
    t_a => fd_ta, t_q => tab_q,
    sd_livre => sd_livre, uso => fd_uso, sd_cs => fd_cs, sd_go => fd_go, sd_tx => fd_tx, sd_rx => sd_rx,
    sd_ocup => sd_ocup, sd_hc => sd_hc,
    fl_req => ff_req, fl_a => ff_a, fl_q => fl_q, fl_ack => fl_ack,
    girando => fd_gira, leds => fd_led, trilha1 => tr1, trilha2 => tr2);
  pausa <= menu_pause or fd_pausa or ut_pausa;

  -- Cartao de disco no slot 7 (cartao SD)
  disco : entity work.disk_card port map (
    clk => CLK_14M, reset => reset, frio => power_on_reset, a => cpu_addr, din => D, we => cpu_we_s, phase_f => phase_f,
    dev_sel => dev_sel(7), io_sel => io_sel(7), io_strobe => c8_7, sel1 => sel1, sel2 => sel2, nimg => nimg,
    boot6 => boot6, sel_ini => sel_ini, ejeta => fd_ejeta, hc => sd_hc,
    esc_we => esc_we, esc_dr => esc_dr, esc_im => esc_im,
    name_we => name_we, name_a => name_a, name_d => name_d, rom_q => rom_q, flash_q => fp_q,
    dout => disk_do, leds => disk_led,
    dono => fd_uso, d_cs => fd_cs, d_go => fd_go, d_tx => fd_tx, ocup => sd_ocup, livre => sd_livre, rx_q => sd_rx,
    sd_clk => SD_CLK, sd_mosi => SD_CMD, sd_cs_n => SD_DAT3, sd_miso => SD_DAT);

  -- SRAM 256K x 16: byte baixo = RAM principal, byte alto = RAM auxiliar.
  -- Na partida a frio grava 0 em $3F4 (invalida o byte de "power-up").
  SRAM_CE_N <= '0';
  -- Quem usa a SRAM, em ordem: partida a frio, Z80, depurador, Apple.
  sram_ok <= not (ap_grava or dm_cyc or (dm_vai and phi0) or cold);
  we_dir <= ram_we or rap_wr;
  SRAM_ADDR <= "00" & x"03F4" when cold = '1'
               else ap_a when ap_dono = '1'
               else "00" & dm_addr(15 downto 0) when dm_cyc = '1'
               else "00" & std_logic_vector(ram_addr);
  sram_do <= x"0000" when cold = '1'
             else ap_ram_do & ap_ram_do when ap_dono = '1'
             else dm_dout & dm_dout when dm_cyc = '1'
             else std_logic_vector(D) & std_logic_vector(D);
  SRAM_DQ <= sram_do when cold = '1' or (ap_dono = '1' and ap_esc = '1') or (dm_cyc = '1' and dm_wr = '1')
                          or (dm_cyc = '0' and we_dir = '1')
             else (others => 'Z');
  we_reg : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then we_q <= ram_we or cold; end if;
  end process;
  -- WE sobe um ciclo antes de o endereco mudar
  SRAM_WE_N <= ap_we_n and rap_we_n and not ((we_q and (cold or (ram_we and not phase_f))) or (dm_we and not cold));
  SRAM_OE_N <= '1' when cold = '1' or (ap_dono = '1' and ap_esc = '1') or (dm_cyc = '1' and dm_wr = '1') or (dm_cyc = '0' and we_dir = '1')
               else '0';
  SRAM_LB_N <= '0' when cold = '1' else (ap_esc and ap_alto) when ap_dono = '1' else dm_addr(16) when dm_cyc = '1'
               else '0' when we_dir = '0' else aux;
  SRAM_UB_N <= '1' when cold = '1' else (ap_esc and not ap_alto) when ap_dono = '1' else not dm_addr(16) when dm_cyc = '1' and dm_wr = '1'
               else '0' when dm_cyc = '1' or we_dir = '0' else not aux;

  -- Depuracao pela RS-232 (115200 8N1)
  dbg : entity work.dbg_serial port map (
    clk => CLK_14M, rstn => locked, rxd => db_rx, txd => db_tx,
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
    name_we => name_we, name_a => name_a, name_d => name_d, f_uso => fd_uso, f_a => fd_ta, t_q => tab_q,
    esc_we => esc_we, esc_dr => esc_dr, esc_im => esc_im, sel_ini => sel_ini, boot6 => boot6, f_tem => fd_tem, troca => fd_troca, tdrive => fd_drive, timg => fd_img,
    sel1 => sel1, sel2 => sel2, pause => menu_pause,
    blank => blank, vs => vs15, rgb_in => video15, rgb_out => rgb15);

  sd : entity work.scandoubler_de1 port map (
    clk_14m => CLK_14M, clk_28m => CLK_28M, hs_in => hs15, rgb_in => rgb15,
    hs_out => VGA_HS, rgb_out => rgb31);
  VGA_R <= rgb31(11 downto 8);
  VGA_G <= rgb31(7 downto 4);
  VGA_B <= rgb31(3 downto 0);
  VGA_VS <= vs15;

  -- Teclado PS/2, com a ROM de teclas do IIe.
  kbd : entity work.keyboard port map (
    PS2_Clk => PS2_CLK, PS2_Data => PS2_DAT, CLK_14M => CLK_14M,
    reads => key_reads, reset => reset, akd => akd, K => K,
    open_apple => open_apple, closed_apple => closed_apple);

  -- Audio pelo codec WM8731 (saida LINE OUT)
  -- volume em SW5..SW4: 00 alto, 01 medio, 10 baixo, 11 mudo
  -- no alto (padrao) a onda usa a escala inteira (complemento de 2)
  mix : entity work.audio_mix port map (
    clk => CLK_14M, frame => aud_req, vol => SW(5 downto 4), speaker => speaker, k7 => k7_out,
    psg_l => mb_l, psg_r => mb_r, fala_l => fala_l, fala_r => fala_r, out_l => aud_l, out_r => aud_r);
  sinc50 : process (CLOCK_50)
  begin
    if rising_edge(CLOCK_50) then rst50 <= rst50(0) & reset; end if;
  end process;
  i2c : entity work.i2c_controller port map (
    CLK => CLOCK_50, SCLK => I2C_SCLK, SDAT => I2C_SDAT, reset => rst50(1));
  codec : entity work.wm8731_audio port map (
    clk => CLK_14M, reset => reset, audio_request => aud_req, data_l => aud_l, data_r => aud_r, cassete => k7_in,
    AUD_ADCLRCK => AUD_ADCLRCK, AUD_ADCDAT => AUD_ADCDAT,
    AUD_DACLRCK => AUD_DACLRCK, AUD_DACDAT => AUD_DACDAT, AUD_BCLK => AUD_BCLK);
  AUD_XCK <= CLK_14M;

  -- Indicadores
  LEDR <= SW;
  -- Um par de LEDs verdes sobre cada botao (leitura, gravacao):
  -- LEDG7..6 drive 1 (sobre o KEY3), LEDG5..4 drive 2 (sobre o KEY2)
  LEDG <= (disk_led(0) or fd_led(0)) & (disk_led(1) or fd_led(1))
          & (disk_led(2) or fd_led(2)) & (disk_led(3) or fd_led(3)) & "0000";
  -- Display: "AP2E"; com um disquete girando, a trilha do drive 1 e a do drive 2
  mostra : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if fd_gira = '1' then
        HEX3 <= hex7(to_integer(tr1)/10);
        HEX2 <= hex7(to_integer(tr1) mod 10);
        HEX1 <= hex7(to_integer(tr2)/10);
        HEX0 <= hex7(to_integer(tr2) mod 10);
      else
        HEX3 <= "0001000";   -- A
        HEX2 <= "0001100";   -- P
        HEX1 <= "0100100";   -- 2
        HEX0 <= "0000110";   -- E
      end if;
    end if;
  end process;
end architecture;

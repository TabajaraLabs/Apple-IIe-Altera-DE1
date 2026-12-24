-------------------------------------------------------------------------------
-- Top level of an Apple //e
-- Szombathelyi György
--
-- Based on:
-- Top level of an Apple ][+
--
-- Stephen A. Edwards, sedwards@cs.columbia.edu
--
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity apple2 is
  port (
    CLK_14M        : in  std_logic;              -- 14.31818 MHz master clock
    pause          : in  std_logic := '0';       -- DE1: para o processador
    parado         : out std_logic;              -- DE1: pausa em vigor
    -- DE1: aceleracao a 3,58 MHz (ver "aceleracao" abaixo)
    turbo          : in  std_logic := '0';       -- chave
    frio           : in  std_logic := '0';       -- ao ligar
    lento_ext      : in  std_logic := '0';       -- disquete girando
    sram_ok        : in  std_logic := '1';       -- SRAM livre do Z80 e do depurador
    rom_ok         : in  std_logic := '1';       -- dado da ROM (flash) pronto
    novo           : out std_logic;              -- comeca outro ciclo do processador
    rap_usa        : out std_logic;              -- ciclo rapido na SRAM agora
    rap_wr         : out std_logic;              -- ... e e de escrita
    rap_we_n       : out std_logic;              -- pulso de escrita
    rom_sel        : out std_logic;              -- DE1: ROM do Apple ($C100-$FFFF) na flash
    rom_d          : in  unsigned(7 downto 0);
    ext_req        : out std_logic;              -- DE1: acesso a RamWorks (SDRAM)
    ext_we         : out std_logic;
    ext_addr       : out unsigned(22 downto 0);  -- banco(7) & endereco(16)
    ext_q          : in  unsigned(7 downto 0) := x"00";
    PALMODE        : in  std_logic := '0';       -- PAL/NTSC selection
    CLK_2M         : out std_logic;
    PHASE_ZERO     : buffer std_logic;
    PHASE_ZERO_R   : buffer std_logic;           -- next clock is PHI0=1
    PHASE_ZERO_F   : buffer std_logic;           -- next clock is PHI0=0
    FLASH_CLK      : in  std_logic;              -- approx. 2 Hz flashing char clock
    reset          : in  std_logic;
    cpu            : in  std_logic;              -- 0 - 6502, 1 - 65C02
    ADDR           : out unsigned(15 downto 0);  -- CPU address
    ram_addr       : out unsigned(15 downto 0);  -- RAM address
    D              : out unsigned(7 downto 0);   -- Data to RAM
    ram_do         : in unsigned(15 downto 0);   -- Data from RAM (lo byte: MAIN RAM, hi byte: AUX RAM)
    aux            : buffer std_logic;           -- Write to MAIN or AUX RAM
    PD             : in unsigned(7 downto 0);    -- Data to CPU from peripherals
    CPU_WE         : out std_logic;
    IRQ_n          : in std_logic := '1';
    NMI_n          : in std_logic := '1';
    ram_we         : out std_logic;              -- RAM write enable
    VIDEO          : out std_logic;
    COLOR_LINE     : out std_logic;
    HBL            : out std_logic;
    VBL            : buffer std_logic;
    K              : in unsigned(7 downto 0);    -- Keyboard data
    KEYSTROBE      : out std_logic;              -- Processor has read key
    AKD            : in std_logic;               -- Any key down flag
    AN             : buffer std_logic_vector(3 downto 0);  -- Annunciator outputs
    -- GAMEPORT input bits:
    --  7    6    5    4    3   2   1    0
    -- pdl3 pdl2 pdl1 pdl0 pb3 pb2 pb1 casette
    GAMEPORT       : in std_logic_vector(7 downto 0);
    PDL_STROBE     : buffer std_logic;           -- Pulses high when C07x read
    STB            : buffer std_logic;           -- Pulses high when C04x read
    IO_SELECT      : out std_logic_vector(7 downto 0);
    DEVICE_SELECT  : out std_logic_vector(7 downto 0);
    IO_STROBE      : out std_logic;
    pcDebugOut     : out unsigned(15 downto 0);
    opcodeDebugOut : out unsigned(7 downto 0);
    speaker        : out std_logic;             -- One-bit speaker output
    k7             : out std_logic;             -- DE1: saida de cassete ($C020)
    dbg_regs       : out std_logic_vector(63 downto 0); -- DE1: PC SP P Y X A
    dbg_sw         : out std_logic_vector(15 downto 0)  -- DE1: chaves de software
    );
end apple2;

architecture rtl of apple2 is

  -- Clocks
  signal CLK_7M : std_logic;
  signal Q3, RAS_N, CAS_N, AX : std_logic;
  signal COLOR_REF : std_logic;
  signal CPU_EN : std_logic;
  signal held, hold : std_logic := '0';        -- DE1: processador parado
  signal rw_bank : unsigned(6 downto 0) := (others => '0');   -- RamWorks
  signal ext : std_logic;
  -- aceleracao
  signal turbo_ok, rap, rap_mem, rap_rom, vale, usa, feito, fim_rap : std_logic := '0';
  signal ativo : std_logic := '1';
  signal en_i, forca, freia : std_logic := '0';
  signal cc : unsigned(1 downto 0) := "00";              -- relogio dentro do ciclo
  signal ew : unsigned(1 downto 0) := "00";              -- passo da escrita rapida
  signal conta : unsigned(2 downto 0) := "111";          -- relogio dentro da meia fase
  signal rap_dl : unsigned(7 downto 0) := x"00";
  signal lento : unsigned(13 downto 0) := (others => '0');

  -- From the timing generator
  signal VIDEO_ADDRESS : unsigned(15 downto 0);
  signal LDPS_N : std_logic;
  signal WNDW_N, GR2 : std_logic;
  signal SEGA, SEGB, SEGC : std_logic;
  
  -- Soft switches
  signal soft_switches : std_logic_vector(7 downto 0) := "00000000";
  signal TEXT_MODE : std_logic;
  signal MIXED_MODE : std_logic;
  signal PAGE2 : std_logic;
  signal HIRES_MODE : std_logic;
  signal DHIRES_MODE : std_logic;

  -- ][e auxilary switches
  signal RAMRD : std_logic;
  signal RAMWRT : std_logic;
  signal CXROM : std_logic;
  signal STORE80 : std_logic;
  signal C3ROM : std_logic;
  signal C8ROM : std_logic;
  signal ALTZP : std_logic;
  signal ALTCHAR : std_logic;
  signal COL80 : std_logic;
  signal SF_D : std_logic;

  -- CPU signals
  signal D_IN : unsigned(7 downto 0);
  signal D_OUT: unsigned(7 downto 0);
  signal A : unsigned(15 downto 0);
  signal T65_A : std_logic_vector(23 downto 0);
  signal T65_DI : std_logic_vector(7 downto 0);
  signal T65_DO : std_logic_vector(7 downto 0);
  signal T65_WE_N : std_logic;
  signal R65C02_A : unsigned(15 downto 0);
  signal R65C02_DO : unsigned(7 downto 0);
  signal R65C02_WE_N : std_logic;
  signal we : std_logic;

  -- Main ROM signals
  signal rom_out : unsigned(7 downto 0);

  -- Address decoder signals
  signal RAM_SELECT : std_logic := '1';
  signal READ_KEY : std_logic := '0';
  signal KEYBOARD_SELECT : std_logic := '0';
  signal TAPE_OUT : std_logic;
  signal SPEAKER_SELECT : std_logic;
  signal SOFTSWITCH_SELECT : std_logic;
  signal ROM_SELECT : std_logic;
  signal GAMEPORT_SELECT : std_logic;
  signal HRAM_CONTROL : std_logic;

  -- Speaker signal
  signal k7_sig : std_logic := '0';
  signal speaker_sig : std_logic := '0';        

  signal CPU_DL, VIDEO_DL : unsigned(7 downto 0);     -- Latched RAM data
  signal VIDEO_DL_LATCH : unsigned(15 downto 0);
  
  -- Bank Switched RAM signals
  signal Dxxx : std_logic;
  signal HRAM_READ : std_logic;
  signal HRAM_PRE_WR : std_logic;
  signal HRAM_WR_N : std_logic;
  signal HRAM_BANK1 : std_logic;
  signal CPU_RAM_ADDR : unsigned(15 downto 0);

  signal HRAM_READ_EN : std_logic;
  signal HRAM_WRITE_EN : std_logic;

  signal ioselect  : std_logic_vector(7 downto 0);
  signal devselect : std_logic_vector(7 downto 0);
  
  signal R_W_n     : std_logic;

begin

  CLK_2M <= Q3;

  ram_addr <= CPU_RAM_ADDR when PHASE_ZERO = '1' or usa = '1' else VIDEO_ADDRESS;
  ram_we <= ((we and RAM_SELECT) or (we and HRAM_WRITE_EN)) and not ext and vale when PHASE_ZERO = '1' else '0';

  -- DE1: RamWorks III. $C071/3/5/7 escolhem o banco auxiliar; o banco 0 e a
  -- auxiliar normal (na SRAM, a unica que o video le); 1 a 127 ficam na SDRAM.
  process (CLK_14M, reset)
  begin
    if reset = '1' then
      rw_bank <= (others => '0');
    elsif rising_edge(CLK_14M) then
      if PHASE_ZERO_R = '1' and vale = '1' and we = '1' and A(15 downto 4) = x"C07"
         and A(3) = '0' and A(0) = '1' then
        rw_bank <= D_OUT(6 downto 0);
      end if;
    end if;
  end process;
  ext <= '1' when aux = '1' and rw_bank /= 0 else '0';
  ext_req <= ext and vale and (RAM_SELECT or HRAM_READ_EN or (we and HRAM_WRITE_EN));
  ext_we <= we and (RAM_SELECT or HRAM_WRITE_EN);
  ext_addr <= rw_bank & CPU_RAM_ADDR;
  CPU_WE <= we;

	CPU_DL <= rap_dl when rap = '1' else ext_q when ext = '1' else ram_do(7 downto 0) when aux = '0' else ram_do(15 downto 8);

  RAM_data_latch : process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if AX = '1' and CAS_N = '0' and RAS_N = '1' and Q3 = '0' and PHASE_ZERO = '0' then
        -- Latch video data at Phase 0
        VIDEO_DL_LATCH <= ram_do;
      end if;
    end if;
  end process;
  VIDEO_DL <= VIDEO_DL_LATCH(7 downto 0) when PHASE_ZERO = '0' else VIDEO_DL_LATCH(15 downto 8);

  ADDR <= A;
  D <= D_OUT;

  IO_SELECT <= ioselect;
  DEVICE_SELECT <= devselect;

  -- Address decoding
--  rom_addr <= (A(13) and A(12)) & (not A(12)) & A(11 downto 0);
  rom_sel <= ROM_SELECT;
  rom_out <= rom_d;
  parado <= held;

  address_decoder: process (A, C3ROM, C8ROM, CXROM, we, vale)
  begin
    ROM_SELECT <= '0';
    RAM_SELECT <= '0';
    KEYBOARD_SELECT <= '0';
    KEYSTROBE <= '0';
    READ_KEY <= '0';
    TAPE_OUT <= '0';
    SPEAKER_SELECT <= '0';
    SOFTSWITCH_SELECT <= '0';
    GAMEPORT_SELECT <= '0';
    PDL_STROBE <= '0';
    STB <= '0';
    HRAM_CONTROL <= '0';
    ioselect <= (others => '0');
    devselect <= (others => '0');
    IO_STROBE <= '0';
    case A(15 downto 14) is
      when "00" | "01" | "10" =>         -- 0000 - BFFF
        RAM_SELECT <= '1';
      when "11" => -- C000 - FFFF
        case A(13 downto 12) is
          when "00" =>                  -- C000 - CFFF
            case A(11 downto 8) is
              when x"0" =>              -- C000 - C0FF
                if vale = '1' then
                case A(7 downto 4) is
                  when x"0" =>          -- C000 - C00F
                     KEYBOARD_SELECT <= '1';
                  when x"1" =>          -- C010 - C01F
                     READ_KEY <= '1';
                     if we = '1' or A(3 downto 0) = x"0" then
                         KEYSTROBE <= '1';
                     end if;
                  when x"2" =>          -- C020 - C02F
                    TAPE_OUT <= '1';
                  when x"3" =>          -- C030 - C03F
                    SPEAKER_SELECT <= '1';
                  when x"4" =>          -- C040 - C04F
                    STB <= '1';
                  when x"5" =>          -- C050 - C05F
                    SOFTSWITCH_SELECT <= '1';
                  when x"6" =>          -- C060 - C06F
                    GAMEPORT_SELECT <= '1';
                  when x"7" =>          -- C070 - C07F
                    PDL_STROBE <= '1';
                  when x"8" =>          -- C080 - C08F
                    HRAM_CONTROL <= '1';
                  when x"9" | x"A" | x"B" | -- C090 - C0FF
                       x"C" | x"D" | x"E" | x"F" =>
                    devselect(TO_INTEGER(A(6 downto 4))) <= '1';
                  when others => null;                
                end case;
                end if;
              when x"1" | x"2" |   -- C100 - C2FF, C400-C7FF
                   x"4" | x"5" | x"6" | x"7" =>
                if CXROM = '1' then
                  ROM_SELECT <= '1';
                else
                  ioselect(TO_INTEGER(A(10 downto 8))) <= vale;
                end if;
              when x"3" => -- C300 - C3FF
                if CXROM = '1' or C3ROM = '0' then
                  ROM_SELECT <= '1';
                else
                  ioselect(TO_INTEGER(A(10 downto 8))) <= vale;
                end if;
              when x"8" | x"9" | x"A" |  -- C800 - CFFF
                   x"B" | x"C" | x"D" | x"E" | x"F" =>
                if CXROM = '1' or C8ROM = '1' then
                  ROM_SELECT <= '1';
                else
                  IO_STROBE <= vale;
                end if;
              when others => null;
            end case;
          when "01" | "10" | "11" =>    -- D000 - FFFF
            ROM_SELECT <= '1';
          when others =>
            null;
        end case;
      when others => null;
    end case;        
  end process address_decoder;

  aux_ctrl: process(A, we, RAMRD, RAMWRT, STORE80, HIRES_MODE, PAGE2, ALTZP)
  begin
    aux <= '0';
    if A(15 downto 9) = "0000000" or A(15 downto 14) = "11" then -- Page 00,01,C0-FF
        aux <= ALTZP;
    elsif A(15 downto 10) = "000001" then -- Page 04-07
        aux <= (STORE80 and PAGE2) or (not STORE80 and (( RAMRD and not we ) or ( RAMWRT and we)));
    elsif A(15 downto 13) = "001" then -- Page 20-3F
        aux <= (STORE80 and PAGE2 and HIRES_MODE) or ((not STORE80 or not HIRES_MODE) and (( RAMRD and not we ) or ( RAMWRT and we)));
    else
        aux <= ( RAMRD and not we ) or ( RAMWRT and we);
    end if;
  end process aux_ctrl;

  speaker_ctrl: process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if PHASE_ZERO_R = '1' and SPEAKER_SELECT = '1' then
        speaker_sig <= not speaker_sig;
      end if;
      if PHASE_ZERO_R = '1' and TAPE_OUT = '1' then k7_sig <= not k7_sig; end if;
    end if;
  end process speaker_ctrl;

  softswitches: process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if PHASE_ZERO_R = '1' and SOFTSWITCH_SELECT = '1' then
        soft_switches(TO_INTEGER(A(3 downto 1))) <= A(0);
      end if;
    end if;
  end process softswitches;

  TEXT_MODE <= soft_switches(0);
  MIXED_MODE <= soft_switches(1);
  PAGE2 <= soft_switches(2);
  HIRES_MODE <= soft_switches(3);
  AN <= soft_switches(7 downto 4);
  DHIRES_MODE <= AN(3);

  hram_ctrl: process (CLK_14M, reset)
  begin
    if reset = '1' then
        HRAM_PRE_WR <= '0';
        HRAM_READ <= '0';
        HRAM_WR_N <= '0';
        HRAM_BANK1 <= '0';
    elsif rising_edge(CLK_14M) then
      if PHASE_ZERO_R = '1' and HRAM_CONTROL = '1' then
        HRAM_BANK1 <= A(3);
        HRAM_PRE_WR <= A(0) and not we;
        if (HRAM_PRE_WR and not we and A(0)) = '1' then
            HRAM_WR_N <= '0';
        elsif A(0) = '0' then
            HRAM_WR_N <= '1';
        end if;
        HRAM_READ <= not (A(0) xor A(1));
      end if;
    end if;
  end process hram_ctrl;

  Dxxx <= '1' when A(15 downto 12) = x"D" else '0';
  CPU_RAM_ADDR <= A(15 downto 13) & (A(12) and not (HRAM_BANK1 and Dxxx)) & A(11 downto 0);
  HRAM_READ_EN <= HRAM_READ and A(15) and A(14) and (A(13) or A(12)); -- Dxxx-Fxxx
  HRAM_WRITE_EN <= not HRAM_WR_N and A(15) and A(14) and (A(13) or A(12)); -- Dxxx-Fxxx

  softswitches_IIe: process (CLK_14M, reset)
  begin
    if reset = '1' then
      STORE80 <= '0';
      RAMRD <= '0';
      RAMWRT <= '0';
      CXROM <= '0';
      ALTZP <= '0';
      C3ROM <= '0';
      C8ROM <= '0';
      COL80 <= '0';
      ALTCHAR <= '0';
    elsif rising_edge(CLK_14M) then
      if A(15 downto 8) = x"C3" and C3ROM = '0' then
        C8ROM <= '1';
      elsif A = x"CFFF" then
        C8ROM <= '0';
      end if;
      if PHASE_ZERO_R = '1' and KEYBOARD_SELECT = '1' and we = '1' then
        case A(3 downto 1) is
        when "000" => STORE80 <= A(0);
        when "001" => RAMRD <= A(0);
        when "010" => RAMWRT <= A(0);
        when "011" => CXROM <= A(0);
        when "100" => ALTZP <= A(0);
        when "101" => C3ROM <= A(0);
        when "110" => COL80 <= A(0);
        when "111" => ALTCHAR <= A(0);
        when others => null;
        end case;
      elsif READ_KEY = '1' and we = '0' then
        case A(3 downto 0) is
        when x"0" => SF_D <= AKD;
        when x"1" => SF_D <= not HRAM_BANK1;
        when x"2" => SF_D <= HRAM_READ;
        when x"3" => SF_D <= RAMRD;
        when x"4" => SF_D <= RAMWRT;
        when x"5" => SF_D <= CXROM;
        when x"6" => SF_D <= ALTZP;
        when x"7" => SF_D <= C3ROM;
        when x"8" => SF_D <= STORE80;
        when x"9" => SF_D <= not VBL;
        when x"A" => SF_D <= TEXT_MODE;
        when x"B" => SF_D <= MIXED_MODE;
        when x"C" => SF_D <= PAGE2;
        when x"D" => SF_D <= HIRES_MODE;
        when x"E" => SF_D <= ALTCHAR;
        when x"F" => SF_D <= COL80;
        when others => null;
        end case;
      end if;
    end if;
  end process softswitches_IIe;

  speaker <= speaker_sig;
  k7 <= k7_sig;

  D_IN <= CPU_DL when RAM_SELECT = '1' or HRAM_READ_EN = '1' else  -- RAM
          K when KEYBOARD_SELECT = '1' else  -- Keyboard
          SF_D & K(6 downto 0) when READ_KEY = '1' else -- ][e softswitches
          GAMEPORT(TO_INTEGER(A(2 downto 0))) & VIDEO_DL_LATCH(6 downto 0)  -- Gameport
             when GAMEPORT_SELECT = '1' else
          rom_out when ROM_SELECT = '1' else  -- ROMs
          VIDEO_DL_LATCH(7 downto 0) when TAPE_OUT = '1' or SPEAKER_SELECT = '1' or STB = '1' or
                        SOFTSWITCH_SELECT = '1' or PDL_STROBE = '1' or
                        HRAM_CONTROL = '1' or A = x"CFFF" else  -- Floating bus
          PD;                           -- Peripherals

  timing : entity work.timing_generator port map (
    CLK_14M        => CLK_14M,
    PALMODE        => PALMODE,
    VID7M          => CLK_7M,
    CAS_N          => CAS_N,
    RAS_N          => RAS_N,
    Q3	           => Q3,
    AX             => AX,
    PHI0           => PHASE_ZERO,
    PHI0_EN_R      => PHASE_ZERO_R,
    PHI0_EN_F      => PHASE_ZERO_F,
    COLOR_REF      => COLOR_REF,
    TEXT_MODE      => TEXT_MODE,
    PAGE2          => PAGE2,
    HIRES_MODE     => HIRES_MODE,
    MIXED_MODE     => MIXED_MODE,
    COL80          => COL80,
    STORE80        => STORE80,
    DHIRES_MODE    => DHIRES_MODE,
    VID7           => VIDEO_DL(7),
    VIDEO_ADDRESS  => VIDEO_ADDRESS,
    SEGA           => SEGA,
    SEGB           => SEGB,
    SEGC           => SEGC,
    GR1            => COLOR_LINE,
    GR2            => GR2,
    VBLANK         => VBL,
    HBLANK         => HBL,
    WNDW_N         => WNDW_N,
    LDPS_N         => LDPS_N);

  video_display : entity work.video_generator port map (
    CLK_14M    => CLK_14M,
    CLK_7M     => CLK_7M,
    GR2        => GR2,
    SEGA       => SEGA,
    SEGB       => SEGB,
    SEGC       => SEGC,
    ALTCHAR    => ALTCHAR,
    WNDW_N     => WNDW_N,
    DL         => VIDEO_DL,
    LDPS_N     => LDPS_N,
    FLASH_CLK  => FLASH_CLK,
    VIDEO      => VIDEO);

  -- DE1: somente o 65C02 (IIe Enhanced)
  we <= not R65C02_WE_N;
  A <= R65C02_A;
  D_OUT <= R65C02_DO;
  -- DE1: so para num ciclo sem efeito colateral (leitura fora de $C0xx, $C4xx
  -- da Mockingboard e $CFxx; o laco da ROM do Disk II roda todo em $C6xx) e
  -- repete esse ciclo ate a pausa acabar
  hold <= '0' when vale = '0' else pause when held = '1' or (we = '0' and A(15 downto 8) /= x"C0" and A(15 downto 8) /= x"C4"
                                    and A(15 downto 8) /= x"CF") else '0';
  process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if PHASE_ZERO_F = '1' and vale = '1' then held <= hold; end if;
    end if;
  end process;
  en_i <= (PHASE_ZERO_F and vale and not hold) or fim_rap;
  CPU_EN <= en_i;

  -- DE1: aceleracao.  Os ciclos em RAM (SRAM) e nas ROMs do Apple duram 4
  -- relogios (3,58 MHz).  Os outros (E/S, cartoes, RamWorks) sao de 1 MHz e
  -- comecam sempre junto com a descida de PHI0, como no barramento de verdade.
  --   $C074: bit 0 = 1 volta a 1 MHz (como na TransWarp); $80 liga sem a chave
  rap_mem <= (RAM_SELECT or HRAM_READ_EN or (we and HRAM_WRITE_EN)) and not ext
             when we = '0' or RAM_SELECT = '1' or HRAM_WRITE_EN = '1' else '0';
  rap_rom <= ROM_SELECT and not we and not HRAM_READ_EN when A /= x"CFFF" else '0';
  rap <= turbo_ok and (rap_mem or rap_rom);
  vale <= ativo and not rap;
  -- na SRAM: 1 relogio para ler, 3 para gravar; nunca nos 2 do video
  usa <= '1' when ew /= 0 or (rap = '1' and rap_mem = '1' and cc /= 0 and feito = '0' and sram_ok = '1'
                              and (PHASE_ZERO = '1' or conta <= 2 or (we = '0' and conta <= 4))) else '0';
  fim_rap <= '1' when rap = '1' and cc = 3 and ((rap_mem = '1' and (feito = '1' or ew = 2))
                                                or (rap_mem = '0' and rom_ok = '1')) else '0';
  rap_usa <= usa;
  rap_wr <= usa and we;
  novo <= en_i;
  process (CLK_14M)
  begin
    if rising_edge(CLK_14M) then
      if PHASE_ZERO_R = '1' or PHASE_ZERO_F = '1' then conta <= "000";
      elsif conta /= 7 then conta <= conta + 1;
      end if;
      if PHASE_ZERO_F = '1' then ativo <= '1';
      elsif fim_rap = '1' then ativo <= '0';
      end if;
      rap_we_n <= '1';
      if usa = '1' and we = '0' then
        feito <= '1';
        if aux = '0' then rap_dl <= ram_do(7 downto 0); else rap_dl <= ram_do(15 downto 8); end if;
      end if;
      case ew is
        when "00" => if usa = '1' and we = '1' then ew <= "01"; rap_we_n <= '0'; end if;
        when "01" => ew <= "10";
        when others => ew <= "00";
      end case;
      if en_i = '1' then
        cc <= "00";
        feito <= '0';
        turbo_ok <= (turbo or forca) and not freia and not pause and not held and not lento_ext and not reset;
        if lento /= 0 then turbo_ok <= '0'; end if;
      elsif cc /= 3 then cc <= cc + 1;
      end if;
      -- depois do alto-falante, do cassete, dos paddles e da Mockingboard, um tempo a 1 MHz
      if PHASE_ZERO_R = '1' then
        if lento /= 0 then lento <= lento - 1; end if;
        if SPEAKER_SELECT = '1' then lento <= (others => '1');               -- 16 ms
        elsif ((PDL_STROBE = '1' and A(3 downto 0) = 0) or TAPE_OUT = '1' or (GAMEPORT_SELECT = '1' and A(3 downto 0) = 0))
              and lento < 4096 then lento <= to_unsigned(4096, 14);
        elsif ioselect(4) = '1' and lento < 128 then lento <= to_unsigned(128, 14);
        end if;
        if vale = '1' and we = '1' and A = x"C074" then freia <= D_OUT(0); forca <= D_OUT(7); end if;
      end if;
      if reset = '1' then freia <= '0'; end if;
      if frio = '1' then forca <= '0'; end if;
    end if;
  end process;

  cpu65c02: entity work.R65C02
    port map (
        reset => not reset,
        clk => CLK_14M,
        enable => CPU_EN,
        nmi_n => NMI_N,
        irq_n => IRQ_N,
        di => D_IN,
        do => R65C02_DO,
        addr => R65C02_A,
        nwe => R65C02_WE_N,
        Regs => dbg_regs
    );

  dbg_sw <= ALTCHAR & COL80 & C3ROM & ALTZP & CXROM & RAMWRT & RAMRD & STORE80
            & DHIRES_MODE & HRAM_BANK1 & (not HRAM_WR_N) & HRAM_READ
            & HIRES_MODE & PAGE2 & MIXED_MODE & TEXT_MODE;

end rtl;

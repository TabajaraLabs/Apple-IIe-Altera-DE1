-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- Mockingboard com fala (dois SSI263) para o slot 4 - DE1 v1.11
-- Dois 6522 (via6522.vhd, Gideon Zweijtzer) e dois AY-3-8913 (YM2149.vhd),
-- a partir do mockingboard.vhd de W. Soltys / gyurco (GPL v3).
-- Diferencas, conferidas com o firmware da Mockingboard Pico (MB-audit):
--  * 6522 na fase real do barramento (escrita na descida de PHI0);
--  * porta A: bits de saida devolvem o que foi escrito; fora do modo de
--    leitura do AY as entradas valem 1;
--  * o reset do Apple tambem cala os AY e a fala;
--  * fala: escrita em $C420 (chip 0), $C440 (chip 1) ou $C460 (os dois);
--    leitura (com A4 = 0) devolve o A/R no bit 7. O A/R do chip 0 vai no CA1
--    do 6522 de $C400 e o do chip 1 no de $C480.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mockingboard is
  port (
    clk : in std_logic;                       -- 14,3 MHz
    phase_r, phase_f : in std_logic;          -- PHI0 vai subir / vai descer
    reset : in std_logic;
    a : in unsigned(15 downto 0);
    din : in unsigned(7 downto 0);
    we : in std_logic;
    io_sel : in std_logic;                    -- $C400-$C4FF
    dout : out unsigned(7 downto 0);
    irq_n : out std_logic;
    audio_l, audio_r : out unsigned(9 downto 0);
    fala_l, fala_r : out signed(15 downto 0));
end entity;

architecture rtl of mockingboard is
  type b8 is array (0 to 1) of std_logic_vector(7 downto 0);
  type b10 is array (0 to 1) of std_logic_vector(9 downto 0);
  signal q, pa_o, pa_t, pa_i, pb_o, ay_q : b8;
  signal aud : b10;
  signal ay_oe_n, irq, sel, wen, ren, wr_fala, ar, ca1 : std_logic_vector(0 to 1);
  signal le_fala : std_logic;
begin
  -- A7 escolhe o par 6522 + AY: $C400 (esquerda) ou $C480 (direita).
  sel(0) <= io_sel and not a(7);
  sel(1) <= io_sel and a(7);
  -- fala
  le_fala <= (a(6) or a(5)) and not a(4);
  wr_fala(0) <= io_sel and we and a(5);
  wr_fala(1) <= io_sel and we and a(6);
  voz : entity work.ssi263x2 port map (
    clk => clk, ce => phase_f, reset => reset, wr => wr_fala,
    rs => a(2 downto 0), din => din, ar => ar,
    snd0 => fala_l, snd1 => fala_r, amostra => open);
  ca1 <= not ar;                               -- o pino A/R e ativo em 0

  dout <= ar(1) & "0000000" when le_fala = '1' and a(6) = '1' else
          ar(0) & "0000000" when le_fala = '1' else
          unsigned(q(0)) when a(7) = '0' else unsigned(q(1));
  irq_n <= not (irq(0) or irq(1));
  audio_l <= unsigned(aud(0));
  audio_r <= unsigned(aud(1));

  g : for i in 0 to 1 generate
    wen(i) <= sel(i) and we and not (a(6) or a(5));
    ren(i) <= sel(i) and not we;
    via : entity work.via6522 port map (
      clock => clk, rising => phase_r, falling => phase_f, reset => reset,
      addr => std_logic_vector(a(3 downto 0)), wen => wen(i), ren => ren(i),
      data_in => std_logic_vector(din), data_out => q(i), phi2_ref => open,
      port_a_o => pa_o(i), port_a_t => pa_t(i), port_a_i => pa_i(i),
      port_b_o => pb_o(i), port_b_t => open, port_b_i => x"FF",
      ca1_i => ca1(i), ca2_o => open, ca2_i => '1', ca2_t => open,
      cb1_o => open, cb1_i => '1', cb1_t => open,
      cb2_o => open, cb2_i => '1', cb2_t => open, irq => irq(i));

    -- Porta A: o AY so dirige o barramento quando esta em modo de leitura.
    pa_i(i) <= (pa_o(i) and pa_t(i)) or (not pa_t(i))
               when ay_oe_n(i) = '1' else
               (pa_o(i) and pa_t(i)) or (ay_q(i) and not pa_t(i));

    -- A porta B da 6522 comanda o AY: PB0 = BC1, PB1 = BDIR, PB2 = reset.
    ay : entity work.YM2149 port map (
      I_DA => pa_o(i), O_DA => ay_q(i), O_DA_OE_L => ay_oe_n(i),
      I_A9_L => '0', I_A8 => '1', I_BDIR => pb_o(i)(1), I_BC2 => '1',
      I_BC1 => pb_o(i)(0), I_SEL_L => '1', I_STEREO => '0',
      O_AUDIO => open, O_CHAN => open, O_AUDIO_L => aud(i), O_AUDIO_R => open,
      I_IOA => x"FF", O_IOA => open, O_IOA_OE_L => open,
      I_IOB => x"FF", O_IOB => open, O_IOB_OE_L => open,
      ENA => phase_f, RESET_L => pb_o(i)(2), CLK => clk);
  end generate;
end architecture;

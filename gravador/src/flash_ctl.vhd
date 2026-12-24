-- flash_ctl - memoria flash da DE1 (4 MB, 8 bits) dividida em cada ciclo do Apple - v1.13
--   PHI0 = 0: um acesso extra (disquete ou registradores), se houver pedido
--   PHI0 = 1: ROMs do Apple (endereco rom_a, dado em rom_q)
-- req e um pulso; o pedido fica guardado ate ser atendido.  ack dura 1 ciclo.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity flash_ctl is
  port (
    clk, phase_f : in std_logic;
    rom_a : in unsigned(21 downto 0);
    rom_q : out unsigned(7 downto 0);
    req, we : in std_logic;
    a : in unsigned(21 downto 0);
    d : in unsigned(7 downto 0);
    q : out unsigned(7 downto 0);
    ack : out std_logic;
    fl_addr : out std_logic_vector(21 downto 0);
    fl_dq : inout std_logic_vector(7 downto 0);
    fl_ce_n, fl_oe_n, fl_we_n, fl_rst_n : out std_logic);
end entity;

architecture rtl of flash_ctl is
  signal t : natural range 0 to 7 := 7;
  signal pend, x, xw, drv : std_logic := '0';
  signal dl : std_logic_vector(7 downto 0) := x"00";
begin
  fl_ce_n <= '0';
  fl_rst_n <= '1';
  fl_dq <= dl when drv = '1' else (others => 'Z');

  process (clk) begin
    if rising_edge(clk) then
      ack <= '0';
      if t /= 7 then t <= t + 1; end if;
      fl_we_n <= '1';
      fl_oe_n <= '0';
      drv <= '0';
      if x = '0' then fl_addr <= std_logic_vector(rom_a); end if;
      if phase_f = '1' then
        t <= 0;
        x <= pend or req;
      elsif x = '1' then
        case t is
          when 0 =>                              -- endereco (e dado) no barramento
            fl_addr <= std_logic_vector(a);
            xw <= we;
            dl <= std_logic_vector(d);
            fl_oe_n <= we;
            drv <= we;
          when 1 | 2 =>
            fl_oe_n <= xw; drv <= xw; fl_we_n <= not xw;
          when 3 =>
            fl_oe_n <= xw; drv <= xw;
          when 4 =>
            fl_oe_n <= xw;
            q <= unsigned(fl_dq);
            ack <= '1';
            x <= '0';
          when others => x <= '0';
        end case;
      end if;
      if req = '1' then pend <= '1'; end if;
      if x = '1' and t = 4 then pend <= '0'; end if;
      rom_q <= unsigned(fl_dq);
    end if;
  end process;
end architecture;

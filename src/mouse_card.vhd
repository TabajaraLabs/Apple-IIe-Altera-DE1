-- Projeto Apple IIe na Altera DE1 - Tabajara Labs, 2026 - GPL v3 ou posterior (src/LICENSE)
-- mouse_card - cartao de mouse, dividindo o slot 5 com a Appli-Card - DE1 v1.17
-- Usa $C0D8-$C0DF (a Appli-Card usa $C0D0-$C0D5).  O programa de $C500 e nosso
-- (sd/mouse5.s): mesma interface do AppleMouse II, outros registradores.
--   R: D8/D9 X, DA/DB Y (o byte baixo congela o alto)  DC estado  DD causas (e apaga)
--   W: D8/D9 e DA/DB valores A e B   DC modo   DF comando:
--      1 lido (apaga "moveu")  2 X = A, Y = B  3 limites de X = A..B  4 limites de Y
--      5 posicao zero  6 canto  7 partida
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mouse_card is
  port (
    clk, reset, phase_f, vbl : in std_logic;
    a : in unsigned(2 downto 0);
    din : in unsigned(7 downto 0);
    we, sel : in std_logic;                        -- sel: $C0D8-$C0DF
    dout : out unsigned(7 downto 0);
    irq_n : out std_logic;
    novo, botao : in std_logic;
    dx, dy : in signed(8 downto 0));
end entity;

architecture rtl of mouse_card is
  -- Tudo em pares: indice 0 = X, 1 = Y.
  type s16 is array (0 to 1) of signed(15 downto 0);
  signal pos, vmin : s16 := (others => (others => '0'));
  signal vmax : s16 := (others => to_signed(1023, 16));
  signal v : s16 := (others => (others => '0'));     -- A e B
  signal alto : unsigned(7 downto 0) := x"00";
  signal modo : unsigned(3 downto 0) := x"0";
  signal bt, bt_ant, moveu, vbl_d : std_logic := '0';
  signal causa : unsigned(3 downto 1) := "000";
  signal st : natural range 0 to 3 := 0;             -- soma X, limita X, soma Y, limita Y
  signal anda : std_logic := '0';
begin
  irq_n <= '0' when causa /= 0 else '1';
  dout <= unsigned(pos(0)(7 downto 0)) when a = 0 else
          unsigned(pos(1)(7 downto 0)) when a = 2 else
          alto when a = 1 or a = 3 else
          bt & bt_ant & moveu & '0' & causa & '0' when a = 4 else
          x"0" & causa & '0' when a = 5 else x"FF";

  process (clk)
    variable i : natural range 0 to 1;
    variable t : signed(15 downto 0);
  begin
    if rising_edge(clk) then
      if novo = '1' and modo(0) = '1' then anda <= '1'; st <= 0; end if;
      -- Quatro passos por pacote: soma X, limita X, soma Y, limita Y.  O Y do PS/2 cresce
      -- para cima e o da tela para baixo, por isso a subtracao.
      if anda = '1' then
        if st >= 2 then i := 1; else i := 0; end if;
        case st is
          when 0 => pos(0) <= pos(0) + dx;
          when 2 => pos(1) <= pos(1) - dy;
          when others =>
            if pos(i) < vmin(i) then pos(i) <= vmin(i); elsif pos(i) > vmax(i) then pos(i) <= vmax(i); end if;
        end case;
        if st = 3 then
          anda <= '0';
          bt <= botao;
          if dx /= 0 or dy /= 0 then moveu <= '1'; if modo(1) = '1' then causa(1) <= '1'; end if; end if;
          if botao /= bt and modo(2) = '1' then causa(2) <= '1'; end if;
        else st <= st + 1;
        end if;
      end if;
      -- Interrupcao no apagamento vertical, a 60 Hz, se o programa pediu (modo bit 3).
      vbl_d <= vbl;
      if vbl = '1' and vbl_d = '0' and modo(3) = '1' and modo(0) = '1' then causa(3) <= '1'; end if;

      if phase_f = '1' and sel = '1' then
        if we = '0' then
          -- Ler o byte baixo congela o alto: o par sai sempre coerente.
          if a = 0 then alto <= unsigned(pos(0)(15 downto 8)); end if;
          if a = 2 then alto <= unsigned(pos(1)(15 downto 8)); end if;
          if a = 5 then causa <= "000"; end if;
        else
          case to_integer(a) is
            when 0 => v(0)(7 downto 0) <= signed(din);
            when 1 => v(0)(15 downto 8) <= signed(din);
            when 2 => v(1)(7 downto 0) <= signed(din);
            when 3 => v(1)(15 downto 8) <= signed(din);
            when 4 => modo <= din(3 downto 0);
            when 7 =>
              case to_integer(din(2 downto 0)) is
                when 1 => moveu <= '0'; bt_ant <= bt;
                when 2 => pos <= v;
                when 3 => vmin(0) <= v(0); vmax(0) <= v(1); pos(0) <= v(0);
                when 4 => vmin(1) <= v(0); vmax(1) <= v(1); pos(1) <= v(0);
                when 5 => pos <= (others => (others => '0'));
                when 6 => pos <= vmin;
                when 7 =>
                  pos <= (others => (others => '0')); vmin <= (others => (others => '0'));
                  vmax <= (others => to_signed(1023, 16)); modo <= x"0"; causa <= "000"; moveu <= '0'; bt_ant <= '0';
                when others => null;
              end case;
            when others => null;
          end case;
        end if;
      end if;
      if reset = '1' then modo <= x"0"; causa <= "000"; moveu <= '0'; anda <= '0'; end if;
    end if;
  end process;
end architecture;

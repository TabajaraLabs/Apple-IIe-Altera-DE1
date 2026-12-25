-- mede o nivel de saida (pico) de cada fonte na mistura
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity tb_audio_mix is end;
architecture t of tb_audio_mix is
  signal clk, fr, sp, k7 : std_logic := '0'; signal pl : unsigned(9 downto 0) := (others => '0'); signal ol, orr : unsigned(15 downto 0);
  signal fl : signed(15 downto 0) := (others => '0'); signal fim : boolean := false; signal vol : std_logic_vector(1 downto 0) := "00";
begin
  clk <= not clk after 35 ns when not fim else '0';
  m : entity work.audio_mix port map (clk, fr, vol, sp, k7, pl, pl, fl, fl, ol, orr);
  process begin loop for i in 1 to 383 loop wait until rising_edge(clk); end loop; fr <= '1'; wait until rising_edge(clk); fr <= '0'; exit when fim; end loop; wait; end process;
  process
    procedure tom(nome : string; ay, fala : integer; s, c : std_logic) is variable mx, mn, v : integer; begin
      for k in 0 to 160 loop
        if k = 130 then mx := -99999; mn := 99999; end if;
        for h in 0 to 1 loop
          if h = 0 then pl <= to_unsigned(ay, 10); fl <= to_signed(fala, 16); sp <= s; k7 <= c;
          else pl <= (others => '0'); fl <= to_signed(-fala, 16); sp <= '0'; k7 <= '0'; end if;
          for q in 1 to 18 loop wait until rising_edge(clk) and fr = '1'; v := to_integer(signed(ol)); if v > mx then mx := v; end if; if v < mn then mn := v; end if; end loop;
        end loop;
      end loop;
      report nome & ": " & integer'image(mn) & " a " & integer'image(mx);
    end;
  begin
    tom("alto-falante", 0, 0, '1', '0'); tom("AY 1 canal vol 15", 255, 0, '0', '0'); tom("AY 1 canal vol 12", 99, 0, '0', '0');
    tom("AY 3 canais vol 12", 297, 0, '0', '0'); tom("AY 3 canais vol 15", 765, 0, '0', '0'); tom("AY 3 canais + falante", 765, 0, '1', '0');
    tom("fala maxima", 0, 32767, '0', '0'); 
    vol <= "01"; tom("falante, volume medio", 0, 0, '1', '0'); fim <= true; wait;
  end process;
end;

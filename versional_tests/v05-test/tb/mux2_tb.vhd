-- mqvhdl:stop-time=80ns
library ieee;
use ieee.std_logic_1164.all;

entity mux2_tb is
end entity mux2_tb;

architecture sim of mux2_tb is
  signal a   : std_logic := '0';
  signal b   : std_logic := '0';
  signal sel : std_logic := '0';
  signal y   : std_logic;
begin
  dut_i : entity work.mux2
    port map (a => a, b => b, sel => sel, y => y);

  stimulus : process
  begin
    a <= '0'; b <= '1'; sel <= '0';
    wait for 10 ns;
    assert y = '0' report "mux select a failed" severity failure;

    sel <= '1';
    wait for 10 ns;
    assert y = '1' report "mux select b failed" severity failure;

    a <= '1'; b <= '0'; sel <= '0';
    wait for 10 ns;
    assert y = '1' report "mux select a high failed" severity failure;

    sel <= '1';
    wait for 10 ns;
    assert y = '0' report "mux select b low failed" severity failure;

    report "mux2_tb passed" severity note;
    wait;
  end process;
end architecture sim;

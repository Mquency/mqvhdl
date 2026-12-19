library ieee;
use ieee.std_logic_1164.all;

entity and_gate_new is
end entity and_gate_new;

architecture sim of and_gate_new is

    signal a : std_logic := '0';
    signal b : std_logic := '0';
    signal y : std_logic;

begin

    dut: entity work.and_gate
        port map (
            a => a,
            b => b,
            y => y
        );

    process
    begin

        a <= '0';
        b <= '0';
        wait for 1 ns;
        assert y = '0' report "AND(0,0) should be 0" severity failure;

        a <= '0';
        b <= '1';
        wait for 1 ns;
        assert y = '0' report "AND(0,1) should be 0" severity failure;

        a <= '1';
        b <= '0';
        wait for 1 ns;
        assert y = '0' report "AND(1,0) should be 0" severity failure;

        a <= '1';
        b <= '1';
        wait for 1 ns;
        assert y = '1' report "AND(1,1) should be 1" severity failure;

        report "and_gate_new passed" severity note;
        wait;

    end process;

end architecture sim;

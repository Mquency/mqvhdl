library ieee;
use ieee.std_logic_1164.all;

entity and_gate_01 is
    port (
        a : in  std_logic;
        b : in  std_logic;
        y : out std_logic
    );
end entity and_gate_01;

architecture rtl_01 of and_gate_01 is
begin

    y <= a and b;

end architecture rtl_01;

----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
-- Description: Self-checking testbench for cell-to-pixel conversion.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_conversion_bit_pixel_simple is
end tb_conversion_bit_pixel_simple;

architecture Behavioral of tb_conversion_bit_pixel_simple is
    signal cell_state : STD_LOGIC := '0';
    signal s_color : STD_LOGIC_VECTOR(2 downto 0);
begin

    uut: entity work.conversion_bit_pixel
        port map (
            cell_state => cell_state,
            s_color => s_color
        );

    stimulus: process
    begin
        cell_state <= '0';
        wait for 1 ns;
        assert s_color = "000"
            report "A dead cell must be rendered black."
            severity failure;

        cell_state <= '1';
        wait for 1 ns;
        assert s_color = "111"
            report "A live cell must be rendered white."
            severity failure;

        cell_state <= '0';
        wait for 1 ns;
        assert s_color = "000"
            report "The output must return to black for a dead cell."
            severity failure;

        report "conversion_bit_pixel: all checks passed." severity note;
        wait;
    end process;

end Behavioral;

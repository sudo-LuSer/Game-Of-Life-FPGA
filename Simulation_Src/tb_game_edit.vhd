----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
-- Description: Self-checking testbench for the grid editor.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_game_edit is
end tb_game_edit;

architecture test of tb_game_edit is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal gest_edit : std_logic := '0';
    signal b_up, b_down, b_left, b_right, b_center : std_logic := '0';
    signal color_in : std_logic := '0';
    signal color_out : std_logic;
    signal x : std_logic_vector(8 downto 0);
    signal y : std_logic_vector(7 downto 0);
    signal gest_RW_RAM : std_logic;

begin
    clk <= not clk after 5 ns;

    dut: entity work.game_edit
        port map (
            clk => clk,
            rst => rst,
            gest_edit => gest_edit,
            b_up => b_up,
            b_down => b_down,
            b_left => b_left,
            b_right => b_right,
            b_center => b_center,
            color_out => color_out,
            x => x,
            y => y,
            gest_RW_RAM => gest_RW_RAM,
            color_in => color_in
        );

    stimulus: process
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        assert x = std_logic_vector(to_unsigned(0, x'length)) and
               y = std_logic_vector(to_unsigned(0, y'length))
            report "Reset must place the cursor at (0,0)."
            severity failure;

        rst <= '0';
        gest_edit <= '1';
        wait until rising_edge(clk); -- INIT -> DEPLACEMENT
        wait for 1 ns;

        b_left <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        b_left <= '0';
        assert x = std_logic_vector(to_unsigned(319, x'length))
            report "Moving left from x=0 must wrap to x=319."
            severity failure;

        b_up <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        b_up <= '0';
        assert y = std_logic_vector(to_unsigned(239, y'length))
            report "Moving up from y=0 must wrap to y=239."
            severity failure;

        b_right <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        b_right <= '0';
        assert x = std_logic_vector(to_unsigned(0, x'length))
            report "Moving right from x=319 must wrap to x=0."
            severity failure;

        b_down <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        b_down <= '0';
        assert y = std_logic_vector(to_unsigned(0, y'length))
            report "Moving down from y=239 must wrap to y=0."
            severity failure;

        color_in <= '0';
        b_center <= '1';
        wait until rising_edge(clk); -- DEPLACEMENT -> WAIT_STATE
        wait for 1 ns;
        b_center <= '0';
        wait until rising_edge(clk); -- WAIT_STATE -> EDIT_CELL
        wait for 1 ns;

        assert gest_RW_RAM = '1' and color_out = '1'
            report "EDIT_CELL must request one write with the inverted cell state."
            severity failure;

        wait until rising_edge(clk); -- EDIT_CELL -> DEPLACEMENT
        wait for 1 ns;
        assert gest_RW_RAM = '0'
            report "The cell write enable must be deasserted after one cycle."
            severity failure;

        report "game_edit: all cursor and cell-toggle checks passed."
            severity note;
        wait;
    end process;

end test;

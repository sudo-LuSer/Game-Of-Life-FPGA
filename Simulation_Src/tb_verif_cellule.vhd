----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
-- Description: Self-checking testbench for Conway cell-state rules.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_verif_cellule is
end tb_verif_cellule;

architecture test of tb_verif_cellule is
    signal clk : std_logic := '0';
    signal raz : std_logic := '1';
    signal ce : std_logic := '0';
    signal E : std_logic := '0';
    signal S : std_logic_vector(4 downto 0) := (others => '0');
    signal EE : std_logic;

begin
    clk <= not clk after 5 ns;

    dut: entity work.verif_cellule
        port map (
            clk => clk,
            raz => raz,
            ce => ce,
            E => E,
            S => S,
            EE => EE
        );

    stimulus: process
        variable expected : std_logic;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        assert EE = '0'
            report "Reset must clear the registered cell state."
            severity failure;

        raz <= '0';
        ce <= '1';

        -- A dead cell is born only with exactly three live neighbours.
        E <= '0';
        for neighbours in 0 to 8 loop
            S <= std_logic_vector(to_unsigned(neighbours, S'length));
            wait until rising_edge(clk);
            wait for 1 ns;
            if neighbours = 3 then
                expected := '1';
            else
                expected := '0';
            end if;
            assert EE = expected
                report "Incorrect birth rule for neighbour count " &
                       integer'image(neighbours)
                severity failure;
        end loop;

        -- A live cell survives with two or three neighbours only.
        E <= '1';
        for neighbours in 0 to 8 loop
            S <= std_logic_vector(to_unsigned(neighbours, S'length));
            wait until rising_edge(clk);
            wait for 1 ns;
            if neighbours = 2 or neighbours = 3 then
                expected := '1';
            else
                expected := '0';
            end if;
            assert EE = expected
                report "Incorrect survival rule for neighbour count " &
                       integer'image(neighbours)
                severity failure;
        end loop;

        report "verif_cellule: all 18 Conway rule checks passed."
            severity note;
        wait;
    end process;

end test;

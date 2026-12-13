library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity verif_cellule is
    Port ( clk : in STD_LOGIC;
           raz : in STD_LOGIC;
           ce : in STD_LOGIC;
           E : in STD_LOGIC;
           S : in STD_LOGIC_VECTOR(4 downto 0);
           EE : out STD_LOGIC);
end verif_cellule;

architecture Behavioral of verif_cellule is
    signal next_cell_state : std_logic := '0';
begin

    -- Conway's rule:
    --   * a live cell survives with 2 or 3 live neighbours;
    --   * a dead cell is born with exactly 3 live neighbours.
    -- The result is registered here and written by the FSM in WRITE_CELL.
    process(clk)
    begin
        if rising_edge(clk) then
            if raz = '1' then
                next_cell_state <= '0';
            elsif ce = '1' then
                if (S = "00011") or ((E = '1') and (S = "00010")) then
                    next_cell_state <= '1';
                else
                    next_cell_state <= '0';
                end if;
            end if;
        end if;
    end process;

    EE <= next_cell_state;

end Behavioral;

----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Create Date: 11/15/2025 06:04:52 PM
-- Design Name:
-- Module Name: verif_cellule - Behavioral
-- Project Name:
-- Target Devices:
-- Tool Versions:
-- Description: Synchronous Conway cell-state update logic.
--
-- Dependencies:
--
-- Revision:
-- Revision 0.02 - Registered Conway rule evaluation
-- Additional Comments:
--   Vivado-generated header and engineer attribution retained.
----------------------------------------------------------------------------------

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;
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

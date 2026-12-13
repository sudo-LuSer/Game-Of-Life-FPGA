----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Create Date: 11/21/2025 02:13:31 PM
-- Design Name:
-- Module Name: game_edit - Behavioral
-- Project Name:
-- Target Devices:
-- Tool Versions:
-- Description: Interactive grid cursor and cell editor.
--
-- Dependencies:
--
-- Revision:
-- Revision 0.02 - Synchronous cursor and bounded coordinates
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

entity game_edit is
    Port ( clk : in STD_LOGIC;
           rst : in STD_LOGIC;
           gest_edit : in STD_LOGIC;
           b_up : in STD_LOGIC;
           b_down : in STD_LOGIC;
           b_left : in STD_LOGIC;
           b_right : in STD_LOGIC;
           b_center : in STD_LOGIC;
           color_out : out STD_LOGIC;
           x : out STD_LOGIC_VECTOR (8 downto 0);
           y : out STD_LOGIC_VECTOR (7 downto 0);
           gest_RW_RAM : out STD_LOGIC;
           color_in : in STD_LOGIC);
end game_edit;

architecture Behavioral of game_edit is

    type state_type is (INIT, DEPLACEMENT, WAIT_STATE, EDIT_CELL);
    signal state_reg : state_type := INIT;

    signal cursor_x : unsigned(8 downto 0) := (others => '0');
    signal cursor_y : unsigned(7 downto 0) := (others => '0');

    constant GRID_WIDTH  : natural := 320;
    constant GRID_HEIGHT : natural := 240;
    constant LAST_X : unsigned(8 downto 0) := to_unsigned(GRID_WIDTH - 1, 9);
    constant LAST_Y : unsigned(7 downto 0) := to_unsigned(GRID_HEIGHT - 1, 8);

begin

    x <= std_logic_vector(cursor_x);
    y <= std_logic_vector(cursor_y);

    -- The selected cell is written for exactly the EDIT_CELL cycle.
    gest_RW_RAM <= '1' when state_reg = EDIT_CELL else '0';
    color_out <= not color_in when state_reg = EDIT_CELL else color_in;

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                state_reg <= INIT;
                cursor_x <= (others => '0');
                cursor_y <= (others => '0');
            elsif gest_edit = '0' then
                state_reg <= INIT;
            else
                case state_reg is
                    when INIT =>
                        state_reg <= DEPLACEMENT;

                    when DEPLACEMENT =>
                        if b_center = '1' then
                            state_reg <= WAIT_STATE;
                        else
                            if b_right = '1' then
                                if cursor_x = LAST_X then
                                    cursor_x <= (others => '0');
                                else
                                    cursor_x <= cursor_x + 1;
                                end if;
                            elsif b_left = '1' then
                                if cursor_x = 0 then
                                    cursor_x <= LAST_X;
                                else
                                    cursor_x <= cursor_x - 1;
                                end if;
                            end if;

                            if b_up = '1' then
                                if cursor_y = 0 then
                                    cursor_y <= LAST_Y;
                                else
                                    cursor_y <= cursor_y - 1;
                                end if;
                            elsif b_down = '1' then
                                if cursor_y = LAST_Y then
                                    cursor_y <= (others => '0');
                                else
                                    cursor_y <= cursor_y + 1;
                                end if;
                            end if;
                        end if;

                    when WAIT_STATE =>
                        state_reg <= EDIT_CELL;

                    when EDIT_CELL =>
                        state_reg <= DEPLACEMENT;
                end case;
            end if;
        end if;
    end process;

end Behavioral;

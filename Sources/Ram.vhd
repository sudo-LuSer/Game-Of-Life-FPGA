----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Create Date: 11/19/2025 07:17:42 PM
-- Design Name:
-- Module Name: Ram - Behavioral
-- Project Name:
-- Target Devices:
-- Tool Versions:
-- Description: Working-grid memory for the Game of Life.
--
-- Dependencies:
--
-- Revision:
-- Revision 0.02 - Add guarded 320x240 addressing
-- Additional Comments:
--   Vivado-generated header and engineer attribution retained.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Ram is
    Port ( clk : in std_logic;
           s_write : in STD_LOGIC;
           s_address : in STD_LOGIC_VECTOR (16 downto 0);
           s_x : in STD_LOGIC_VECTOR (8 downto 0);
           s_y : in STD_LOGIC_VECTOR (7 downto 0);
           s_color_in : in std_logic;
           s_color_out : out std_logic);
end Ram;

architecture Behavioral of Ram is

    type grid_ram_type is array (0 to 76799) of std_logic;
    signal grid_ram : grid_ram_type := (others => '0');

    -- The full coordinate ranges are representable on the input ports:
    -- x = 0..511 and y = 0..255. Keep the intermediate wide enough to
    -- detect invalid coordinates before indexing the 320x240 memory.
    signal read_address : integer range 0 to 82111 := 0;
    signal write_address : integer range 0 to 131071 := 0;

begin

    read_address <= to_integer(unsigned(s_y)) * 320 +
                    to_integer(unsigned(s_x));
    write_address <= to_integer(unsigned(s_address));

    process(clk)
    begin
        if rising_edge(clk) then
            if s_write = '1' then
                if unsigned(s_address) < to_unsigned(76800, 17) then
                    grid_ram(write_address) <= s_color_in;
                end if;
            else
                if unsigned(s_x) < to_unsigned(320, 9) and
                   unsigned(s_y) < to_unsigned(240, 8) then
                    s_color_out <= grid_ram(read_address);
                else
                    s_color_out <= '0';
                end if;
            end if;
        end if;
    end process;

end Behavioral;

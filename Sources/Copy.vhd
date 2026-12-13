----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Design Name: Conway's Game of Life
-- Module Name: Copy - Behavioral
-- Project Name: Game-Of-Life-FPGA
-- Description: Copies the working grid into the previous-generation RAM.
--
-- Revision:
-- Revision 0.02 - Flush the final synchronous RAM read before completion
-- Additional Comments:
--   The extra flush cycle is required because the source RAM has a
--   registered read output and the destination RAM writes synchronously.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Copy is
    Port (
        clk       : in  STD_LOGIC;
        raz       : in  STD_LOGIC;
        ce        : in  STD_LOGIC;
        copy_done : out STD_LOGIC;
        s_x       : out STD_LOGIC_VECTOR(8 downto 0);
        s_y       : out STD_LOGIC_VECTOR(7 downto 0);
        s_address : out STD_LOGIC_VECTOR(16 downto 0)
    );
end Copy;

architecture Behavioral of Copy is

    signal count_x      : unsigned(8 downto 0)  := (others => '0');
    signal count_y      : unsigned(7 downto 0)  := (others => '0');
    signal addr_reg     : unsigned(16 downto 0) := (others => '0');
    signal done_reg     : std_logic := '0';
    signal flush_pending: std_logic := '0';

    constant MAX_X : unsigned(8 downto 0) := to_unsigned(319, 9);
    constant MAX_Y : unsigned(7 downto 0) := to_unsigned(239, 8);

begin

    process(clk)
        variable current_address : unsigned(16 downto 0);
    begin
        if rising_edge(clk) then
            if raz = '1' then
                count_x <= (others => '0');
                count_y <= (others => '0');
                addr_reg <= (others => '0');
                done_reg <= '0';
                flush_pending <= '0';

            elsif ce = '0' then
                count_x <= (others => '0');
                count_y <= (others => '0');
                addr_reg <= (others => '0');
                done_reg <= '0';
                flush_pending <= '0';

            elsif flush_pending = '1' then
                -- Keep CE asserted for this extra clock. During this edge,
                -- RAM_copy consumes addr_reg=76799 and the source RAM's
                -- registered data for cell (319,239).
                done_reg <= '1';
                flush_pending <= '0';

            else
                current_address :=
                    resize(count_y * to_unsigned(320, 9) + count_x, 17);
                addr_reg <= current_address;
                done_reg <= '0';

                if count_x = MAX_X and count_y = MAX_Y then
                    count_x <= (others => '0');
                    count_y <= (others => '0');
                    flush_pending <= '1';
                elsif count_x = MAX_X then
                    count_x <= (others => '0');
                    count_y <= count_y + 1;
                else
                    count_x <= count_x + 1;
                end if;
            end if;
        end if;
    end process;

    copy_done <= done_reg;
    s_x <= std_logic_vector(count_x);
    s_y <= std_logic_vector(count_y);
    s_address <= std_logic_vector(addr_reg);

end Behavioral;

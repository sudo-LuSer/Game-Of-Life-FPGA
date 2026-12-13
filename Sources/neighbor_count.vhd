----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Create Date: 12/13/2026
-- Design Name: Conway's Game of Life
-- Module Name: neighbor_count - Behavioral
-- Project Name: Game-Of-Life-FPGA
-- Target Devices: Xilinx FPGA
-- Tool Versions: VHDL-2008 compatible
-- Description:
--   Sequentially counts the live neighbours around one cell on a
--   320 x 240 grid. Supports synchronous RAM read latency.
--
-- Dependencies: IEEE.STD_LOGIC_1164, IEEE.NUMERIC_STD
--
-- Revision:
-- Revision 0.02 - Reset handling and invalid-coordinate protection
-- Additional Comments:
--   Finite boundaries: out-of-grid neighbours are ignored.
--   The cell itself is never included in the neighbour count.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity neighbor_count is
    Port (
        clk             : in  STD_LOGIC;
        raz             : in  STD_LOGIC;
        ce              : in  STD_LOGIC;
        x               : in  STD_LOGIC_VECTOR(8 downto 0);
        y               : in  STD_LOGIC_VECTOR(7 downto 0);
        neighbors_count : out STD_LOGIC_VECTOR(4 downto 0);
        cell_data_in    : in  STD_LOGIC;
        FIN             : out STD_LOGIC;
        x_neighbor      : out STD_LOGIC_VECTOR(8 downto 0);
        y_neighbor      : out STD_LOGIC_VECTOR(7 downto 0)
    );
end neighbor_count;

architecture Behavioral of neighbor_count is

    type state_type is (IDLE, COMPUTE, WAIT_READ, READ_NEIGHBORS, DONE);
    signal state : state_type := IDLE;

    signal neighbor_index : integer range 0 to 8 := 0;
    signal count_reg : unsigned(4 downto 0) := (others => '0');
    signal count_out_reg : unsigned(4 downto 0) := (others => '0');
    signal fin_reg : std_logic := '0';

    signal x_neighbor_reg : unsigned(8 downto 0) := (others => '0');
    signal y_neighbor_reg : unsigned(7 downto 0) := (others => '0');

    type offset_array is array (0 to 7) of integer;
    -- Neighbour order: NW, N, NE, W, E, SW, S, SE.
    constant dx : offset_array := (-1, 0, 1, -1, 1, -1, 0, 1);
    constant dy : offset_array := (-1, -1, -1, 0, 0, 1, 1, 1);

    constant GRID_WIDTH  : integer := 320;
    constant GRID_HEIGHT : integer := 240;

begin

    process(clk)
        variable temp_x : integer;
        variable temp_y : integer;
        variable is_valid : boolean;
    begin
        if rising_edge(clk) then
            if raz = '1' then
                state <= IDLE;
                neighbor_index <= 0;
                count_reg <= (others => '0');
                count_out_reg <= (others => '0');
                fin_reg <= '0';
                x_neighbor_reg <= (others => '0');
                y_neighbor_reg <= (others => '0');

            elsif ce = '0' then
                -- CE low aborts any in-progress scan and returns to idle.
                state <= IDLE;
                neighbor_index <= 0;
                count_reg <= (others => '0');
                fin_reg <= '0';
                x_neighbor_reg <= (others => '0');
                y_neighbor_reg <= (others => '0');

            else
                case state is
                    when IDLE =>
                        fin_reg <= '0';
                        count_reg <= (others => '0');
                        neighbor_index <= 0;

                        -- A scan is meaningful only for a cell inside the grid.
                        if to_integer(unsigned(x)) < GRID_WIDTH and
                           to_integer(unsigned(y)) < GRID_HEIGHT then
                            state <= COMPUTE;
                        else
                            state <= DONE;
                        end if;

                    when COMPUTE =>
                        if neighbor_index < 8 then
                            temp_x := to_integer(unsigned(x)) + dx(neighbor_index);
                            temp_y := to_integer(unsigned(y)) + dy(neighbor_index);

                            is_valid := (temp_x >= 0) and
                                        (temp_x < GRID_WIDTH) and
                                        (temp_y >= 0) and
                                        (temp_y < GRID_HEIGHT);

                            if is_valid then
                                x_neighbor_reg <= to_unsigned(temp_x, x_neighbor_reg'length);
                                y_neighbor_reg <= to_unsigned(temp_y, y_neighbor_reg'length);
                                state <= WAIT_READ;
                            else
                                neighbor_index <= neighbor_index + 1;
                            end if;
                        else
                            state <= DONE;
                        end if;

                    when WAIT_READ =>
                        -- One clock is reserved for the synchronous RAM
                        -- to register cell_data_in at the selected address.
                        state <= READ_NEIGHBORS;

                    when READ_NEIGHBORS =>
                        if cell_data_in = '1' then
                            count_reg <= count_reg + 1;
                        end if;
                        neighbor_index <= neighbor_index + 1;
                        state <= COMPUTE;

                    when DONE =>
                        count_out_reg <= count_reg;
                        fin_reg <= '1';
                        state <= IDLE;
                end case;
            end if;
        end if;
    end process;

    neighbors_count <= std_logic_vector(count_out_reg);
    FIN <= fin_reg;
    x_neighbor <= std_logic_vector(x_neighbor_reg);
    y_neighbor <= std_logic_vector(y_neighbor_reg);

end Behavioral;

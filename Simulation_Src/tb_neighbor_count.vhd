----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Create Date: 12/13/2026
-- Design Name: Game of Life neighbour counter verification
-- Module Name: tb_neighbor_count - Behavioral
-- Project Name: Game-Of-Life-FPGA
-- Target Devices: Simulation
-- Tool Versions: GHDL / Vivado Simulator
-- Description:
--   Self-checking verification of neighbour_count, including synchronous
--   RAM read latency, all eight offsets, all possible counts, boundaries,
--   invalid coordinates, reset and CE-abort behaviour.
--
-- Dependencies: neighbor_count
--
-- Revision:
-- Revision 1.00 - Initial self-checking verification environment
-- Additional Comments:
--   The memory model registers its read data on the rising edge, matching
--   the synchronous read behaviour of Sources/RAM_copy.vhd.
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_neighbor_count is
end tb_neighbor_count;

architecture test of tb_neighbor_count is

    constant CLK_PERIOD : time := 10 ns;

    type offset_array is array (0 to 7) of integer;
    constant DX : offset_array := (-1, 0, 1, -1, 1, -1, 0, 1);
    constant DY : offset_array := (-1, -1, -1, 0, 0, 1, 1, 1);

    -- Memory-model modes:
    -- 0: all cells dead
    -- 1: a programmable subset of the eight neighbours is alive
    -- 2: only the centre cell is alive
    -- 3: all cells are alive
    -- 4: only cells across the opposite edges are alive
    signal memory_mode : natural range 0 to 4 := 0;
    signal neighbor_mask : std_logic_vector(7 downto 0) := (others => '0');

    signal clk : std_logic := '0';
    signal raz : std_logic := '1';
    signal ce : std_logic := '0';
    signal x : std_logic_vector(8 downto 0) := (others => '0');
    signal y : std_logic_vector(7 downto 0) := (others => '0');
    signal neighbors_count : std_logic_vector(4 downto 0);
    signal cell_data_in : std_logic := '0';
    signal fin : std_logic;
    signal x_neighbor : std_logic_vector(8 downto 0);
    signal y_neighbor : std_logic_vector(7 downto 0);

    function memory_value(
        read_x : integer;
        read_y : integer;
        center_x : integer;
        center_y : integer;
        mode : natural;
        mask : std_logic_vector(7 downto 0)
    ) return std_logic is
    begin
        case mode is
            when 0 =>
                return '0';

            when 1 =>
                for k in 0 to 7 loop
                    if mask(k) = '1' and
                       read_x = center_x + DX(k) and
                       read_y = center_y + DY(k) then
                        return '1';
                    end if;
                end loop;
                return '0';

            when 2 =>
                if read_x = center_x and read_y = center_y then
                    return '1';
                end if;
                return '0';

            when 3 =>
                return '1';

            when others =>
                -- For a scan centred at (0,0), these locations are across
                -- the opposite boundaries and must not be counted.
                if (read_x = 319 and read_y = 0) or
                   (read_x = 0 and read_y = 239) or
                   (read_x = 319 and read_y = 239) then
                    return '1';
                end if;
                return '0';
        end case;
    end function;

begin

    clk <= not clk after CLK_PERIOD / 2;

    dut: entity work.neighbor_count
        port map (
            clk             => clk,
            raz             => raz,
            ce              => ce,
            x               => x,
            y               => y,
            neighbors_count => neighbors_count,
            cell_data_in    => cell_data_in,
            FIN             => fin,
            x_neighbor      => x_neighbor,
            y_neighbor      => y_neighbor
        );

    -- Synchronous read-only reference-memory model.
    -- Data is registered on the rising edge, like RAM_copy.vhd.
    memory_model : process(clk)
    begin
        if rising_edge(clk) then
            if raz = '1' then
                cell_data_in <= '0';
            elsif ce = '1' then
                cell_data_in <= memory_value(
                    to_integer(unsigned(x_neighbor)),
                    to_integer(unsigned(y_neighbor)),
                    to_integer(unsigned(x)),
                    to_integer(unsigned(y)),
                    memory_mode,
                    neighbor_mask
                );
            else
                cell_data_in <= '0';
            end if;
        end if;
    end process;

    stimulus : process

        procedure run_case(
            constant test_name : in string;
            constant center_x : in natural;
            constant center_y : in natural;
            constant expected_count : in natural;
            constant expected_latency : in natural
        ) is
            variable cycles : natural := 0;
            variable completed : boolean := false;
        begin
            wait until falling_edge(clk);
            x <= std_logic_vector(to_unsigned(center_x, x'length));
            y <= std_logic_vector(to_unsigned(center_y, y'length));
            ce <= '1';

            for timeout in 0 to 40 loop
                wait until rising_edge(clk);
                wait for 1 ns;
                cycles := cycles + 1;

                if fin = '1' then
                    completed := true;
                    exit;
                end if;
            end loop;

            assert completed
                report test_name & ": timeout waiting for FIN."
                severity failure;

            assert unsigned(neighbors_count) = to_unsigned(expected_count, 5)
                report test_name & ": expected " & integer'image(expected_count) &
                       " neighbours, got " &
                       integer'image(to_integer(unsigned(neighbors_count))) & "."
                severity failure;

            assert cycles = expected_latency
                report test_name & ": expected latency " &
                       integer'image(expected_latency) & " cycles, got " &
                       integer'image(cycles) & "."
                severity failure;

            -- FIN must be a one-clock pulse even if CE remains asserted.
            wait until rising_edge(clk);
            wait for 1 ns;
            assert fin = '0'
                report test_name & ": FIN must deassert after one cycle."
                severity failure;

            ce <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        variable mask_value : std_logic_vector(7 downto 0);
    begin

        -- Reset and check the defined idle outputs.
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        assert fin = '0'
            report "FIN must be low during reset."
            severity failure;
        assert unsigned(neighbors_count) = 0
            report "Neighbour count must be cleared by reset."
            severity failure;

        raz <= '0';
        memory_mode <= 0;
        neighbor_mask <= (others => '0');

        -- 1. Test each neighbour coordinate in isolation.
        --    Missing WAIT_READ cycles are detected by the synchronous model.
        for k in 0 to 7 loop
            mask_value := (others => '0');
            mask_value(k) := '1';
            memory_mode <= 1;
            neighbor_mask <= mask_value;
            wait for 1 ns;
            run_case("Isolated neighbour " & integer'image(k), 10, 10, 1, 27);
        end loop;

        -- 2. Exhaustively test all nine possible live-neighbour counts.
        for population in 0 to 8 loop
            mask_value := (others => '0');
            if population > 0 then
                for k in 0 to population - 1 loop
                    mask_value(k) := '1';
                end loop;
            end if;
            memory_mode <= 1;
            neighbor_mask <= mask_value;
            wait for 1 ns;
            run_case("Interior population " & integer'image(population),
                     10, 10, population, 27);
        end loop;

        -- 3. The centre cell itself must never be counted.
        memory_mode <= 2;
        wait for 1 ns;
        run_case("Centre cell excluded", 10, 10, 0, 27);

        -- 4. All neighbours alive: interior, four corners and four edges.
        memory_mode <= 3;
        wait for 1 ns;
        run_case("Interior all alive", 160, 120, 8, 27);

        run_case("Top-left corner", 0, 0, 3, 17);
        run_case("Top-right corner", 319, 0, 3, 17);
        run_case("Bottom-left corner", 0, 239, 3, 17);
        run_case("Bottom-right corner", 319, 239, 3, 17);

        run_case("Top edge", 100, 0, 5, 21);
        run_case("Bottom edge", 100, 239, 5, 21);
        run_case("Left edge", 0, 100, 5, 21);
        run_case("Right edge", 319, 100, 5, 21);

        -- 5. Opposite-edge cells must not be counted via coordinate wrap.
        memory_mode <= 4;
        wait for 1 ns;
        run_case("No toroidal wrap-around", 0, 0, 0, 17);

        -- 6. Invalid centre coordinates complete with zero neighbours.
        memory_mode <= 3;
        wait for 1 ns;
        run_case("Invalid X coordinate", 320, 100, 0, 2);
        run_case("Invalid Y coordinate", 100, 240, 0, 2);

        -- 7. Dropping CE mid-scan aborts cleanly; a later scan still works.
        wait until falling_edge(clk);
        x <= std_logic_vector(to_unsigned(10, x'length));
        y <= std_logic_vector(to_unsigned(10, y'length));
        ce <= '1';
        for k in 0 to 5 loop
            wait until rising_edge(clk);
        end loop;
        wait until falling_edge(clk);
        ce <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert fin = '0'
            report "FIN must remain low when an in-progress scan is aborted."
            severity failure;

        run_case("Restart after CE abort", 10, 10, 8, 27);

        report "tb_neighbor_count: all 31 self-checking scenarios passed."
            severity note;
        wait;
    end process;

end test;

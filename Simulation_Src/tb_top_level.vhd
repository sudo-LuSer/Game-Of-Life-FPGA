----------------------------------------------------------------------------------
-- Company:
-- Engineer: Nasr-allah Hitar & Alexandre Bromet
--
-- Design Name: Game of Life top-level integration verification
-- Module Name: tb_top_level - Behavioral
-- Project Name: Game-Of-Life-FPGA
-- Description:
--   Runs the real affichage_vga top level from reset through initialization,
--   generation copy, full Conway update and VGA framebuffer rendering.
--
-- Verification strategy:
--   1. Use a deterministic non-zero LFSR seed.
--   2. Build an independent reference grid and compute one Conway generation.
--   3. Observe the actual top-level FSM through its existing LED debug outputs.
--   4. Reconstruct VGA raster coordinates from HS/VS and compare every active
--      physical pixel against the independently calculated reference grid.
--
-- Dependencies: all RTL modules instantiated by affichage_vga
-- Tool: GHDL / Vivado Simulator, VHDL-2008
--
-- Revision:
-- Revision 1.01 - Pixel-by-pixel end-to-end VGA verification
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use std.env.all;

entity tb_top_level is
end tb_top_level;

architecture test of tb_top_level is

    constant CLK_PERIOD : time := 10 ns;
    constant TEST_SEED : natural := 19;

    constant GRID_WIDTH  : natural := 320;
    constant GRID_HEIGHT : natural := 240;
    constant GRID_SIZE   : natural := GRID_WIDTH * GRID_HEIGHT;

    -- VGA timing in Sources/vga_bitmap_320x240.vhd:
    -- 640x480 active pixels, 800x525 total raster, 25 MHz pixel clock.
    -- The design uses a 100 MHz system clock (4 clocks per VGA pixel).
    constant SYSTEM_CLOCKS_PER_PIXEL : natural := 4;
    constant H_BACK_PORCH_PIXELS : natural := 48;
    constant V_BACK_PORCH_LINES : natural := 33;
    constant FIRST_PIXEL_SAMPLE_OFFSET : natural :=
        H_BACK_PORCH_PIXELS * SYSTEM_CLOCKS_PER_PIXEL + 3;

    type grid_t is array (0 to GRID_SIZE - 1) of std_logic;
    type vga_line_t is array (0 to 799) of std_logic_vector(11 downto 0);

    function reference_grid(seed_value : natural) return grid_t is
        variable previous_grid : grid_t := (others => '0');
        variable next_grid : grid_t := (others => '0');
        variable state_reg : unsigned(16 downto 0) :=
            to_unsigned(seed_value, 17);
        variable feedback : std_logic;
        variable x_pos : integer;
        variable y_pos : integer;
        variable neighbor_x : integer;
        variable neighbor_y : integer;
        variable neighbor_total : natural;
        variable address : natural;
    begin
        -- Reproduce the 17-bit LFSR initialization stream independently.
        for cell in 0 to GRID_SIZE - 1 loop
            if std_logic_vector(state_reg(3 downto 0)) = "0000" then
                previous_grid(cell) := '1';
            else
                previous_grid(cell) := '0';
            end if;

            feedback := state_reg(16) xor state_reg(13);
            state_reg := state_reg(15 downto 0) & feedback;
        end loop;

        -- Independent Conway reference model with finite, non-wrapping edges.
        for y in 0 to GRID_HEIGHT - 1 loop
            for x in 0 to GRID_WIDTH - 1 loop
                neighbor_total := 0;
                for dy in -1 to 1 loop
                    for dx in -1 to 1 loop
                        if (dx /= 0) or (dy /= 0) then
                            neighbor_x := x + dx;
                            neighbor_y := y + dy;
                            if neighbor_x >= 0 and neighbor_x < GRID_WIDTH and
                               neighbor_y >= 0 and neighbor_y < GRID_HEIGHT then
                                address := neighbor_y * GRID_WIDTH + neighbor_x;
                                if previous_grid(address) = '1' then
                                    neighbor_total := neighbor_total + 1;
                                end if;
                            end if;
                        end if;
                    end loop;
                end loop;

                address := y * GRID_WIDTH + x;
                if neighbor_total = 3 or
                   (previous_grid(address) = '1' and neighbor_total = 2) then
                    next_grid(address) := '1';
                else
                    next_grid(address) := '0';
                end if;
            end loop;
        end loop;

        return next_grid;
    end function;

    function count_live_cells(cells : grid_t) return natural is
        variable live_total : natural := 0;
    begin
        for address in cells'range loop
            if cells(address) = '1' then
                live_total := live_total + 1;
            end if;
        end loop;
        return live_total;
    end function;

    constant EXPECTED_GRID : grid_t := reference_grid(TEST_SEED);
    constant EXPECTED_LIVE_CELLS : natural :=
        count_live_cells(EXPECTED_GRID);

    signal clk : std_logic := '0';
    signal raz : std_logic := '1';
    signal btnc : std_logic := '0';
    signal btnr : std_logic := '0';
    signal btnl : std_logic := '0';
    signal btnu : std_logic := '0';
    signal btnd : std_logic := '0';
    signal sw : std_logic_vector(7 downto 0) := (others => '0');

    signal VGA_hs : std_logic;
    signal VGA_vs : std_logic;
    signal VGA_color : std_logic_vector(11 downto 0);
    signal led : std_logic_vector(8 downto 0);

begin

    clk <= not clk after CLK_PERIOD / 2;

    dut : entity work.affichage_vga
        generic map (
            INIT_SEED_OVERRIDE => TEST_SEED
        )
        port map (
            clk       => clk,
            raz       => raz,
            btnc      => btnc,
            btnr      => btnr,
            btnl      => btnl,
            btnu      => btnu,
            btnd      => btnd,
            VGA_hs    => VGA_hs,
            VGA_vs    => VGA_vs,
            VGA_color => VGA_color,
            sw        => sw,
            led       => led
        );

    stimulus : process
        variable logical_x : natural;
        variable logical_y : natural;
        variable expected_color : std_logic_vector(11 downto 0);
        variable checked_pixels : natural := 0;
        variable white_pixels : natural := 0;
        variable first_line_samples : vga_line_t;
        variable candidate_offset : natural := 0;
        variable best_offset : natural := 0;
        variable offset_matches : natural := 0;
        variable best_matches : natural := 0;
    begin

        assert EXPECTED_LIVE_CELLS = 3840
            report "Reference model changed unexpectedly for TEST_SEED=19."
            severity failure;

        -- Synchronous reset.
        raz <= '1';
        for i in 0 to 4 loop
            wait until rising_edge(clk);
        end loop;
        wait until falling_edge(clk);
        raz <= '0';

        -- Initialization must complete and the controller must progress
        -- through the complete generation update.
        wait until led(7) = '1' for 5 ms;
        assert led(7) = '1'
            report "Top level timed out during LFSR grid initialization."
            severity failure;

        wait until led(5 downto 0) = "000010" for 5 ms;
        assert led(5 downto 0) = "000010"
            report "FSM did not enter COPY after initialization."
            severity failure;

        wait until led(5 downto 0) = "000100" for 5 ms;
        assert led(5 downto 0) = "000100"
            report "FSM did not enter COMPTE after generation copy."
            severity failure;

        wait until led(5 downto 0) = "001000" for 5 ms;
        assert led(5 downto 0) = "001000"
            report "FSM did not enter COUNT_NEIGHBOUR."
            severity failure;

        wait until led(5 downto 0) = "001001" for 5 ms;
        assert led(5 downto 0) = "001001"
            report "FSM did not complete neighbour counting and enter WAIT_RW."
            severity failure;

        wait until led(5 downto 0) = "010000" for 5 ms;
        assert led(5 downto 0) = "010000"
            report "FSM did not enter VERIF_CELLULE."
            severity failure;

        wait until led(5 downto 0) = "011000" for 5 ms;
        assert led(5 downto 0) = "011000"
            report "FSM did not enter WRITE_CELL."
            severity failure;

        -- The complete grid must be evaluated before VGA rendering starts.
        wait until led(5 downto 0) = "100000" for 40 ms;
        assert led(5 downto 0) = "100000"
            report "FSM timed out before AFFICHAGE."
            severity failure;

        wait until led(5 downto 0) = "101010" for 10 ms;
        assert led(5 downto 0) = "101010"
            report "VGA framebuffer scan did not complete (WAIT_VGA not reached)."
            severity failure;

        assert led(7) = '1'
            report "Initialization-done status was lost."
            severity failure;

        -- Synchronize to the start of vertical back porch. VGA_vs is low
        -- during the two-line vertical synchronization pulse.
        wait until falling_edge(VGA_vs) for 20 ms;
        assert VGA_vs = '0'
            report "VGA vertical synchronization did not start."
            severity failure;

        wait until rising_edge(VGA_vs) for 100 us;
        assert VGA_vs = '1'
            report "VGA vertical synchronization did not end."
            severity failure;

        -- Skip the 33 vertical back-porch lines. Each rising HS edge marks
        -- the end of one horizontal synchronization pulse.
        for line_skip in 1 to V_BACK_PORCH_LINES loop
            wait until rising_edge(VGA_hs) for 40 us;
            assert VGA_hs'event
                report "Timed out while locating the first active VGA line."
                severity failure;
        end loop;

        -- Capture one complete horizontal line, then determine the exact
        -- active-video sample phase relative to the exported HS signal.
        -- This accounts for the registered sync and colour pipelines without
        -- assuming that their latencies are identical.
        for sample_index in 0 to 799 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            first_line_samples(sample_index) := VGA_color;

            if sample_index < 799 then
                for subcycle in 1 to SYSTEM_CLOCKS_PER_PIXEL loop
                    wait until rising_edge(clk);
                end loop;
            end if;
        end loop;

        -- The first two logical rows are identical for this deterministic
        -- seed. Search only the horizontal blanking/active boundary region;
        -- a valid phase must make all 640 physical pixels of row zero match.
        for candidate in 0 to 160 loop
            candidate_offset := candidate;
            offset_matches := 0;

            for physical_x in 0 to 639 loop
                logical_x := physical_x / 2;
                if EXPECTED_GRID(logical_x) = '1' then
                    expected_color := x"FFF";
                else
                    expected_color := x"000";
                end if;

                if first_line_samples(candidate_offset + physical_x) =
                   expected_color then
                    offset_matches := offset_matches + 1;
                end if;
            end loop;

            if offset_matches > best_matches then
                best_matches := offset_matches;
                best_offset := candidate_offset;
            end if;
        end loop;

        assert best_matches = 640
            report "Could not align the first VGA raster row with the reference. " &
                   "Best horizontal offset=" & integer'image(best_offset) &
                   " pixels; matching samples=" & integer'image(best_matches) &
                   "/640."
            severity failure;

        report "VGA active-pixel phase identified at " &
               integer'image(best_offset) &
               " sampled pixel periods after HS rising edge."
            severity note;

        -- Check the calibrated first row.
        for physical_x in 0 to 639 loop
            logical_x := physical_x / 2;
            if EXPECTED_GRID(logical_x) = '1' then
                expected_color := x"FFF";
            else
                expected_color := x"000";
            end if;

            assert first_line_samples(best_offset + physical_x) =
                   expected_color
                report "VGA pixel mismatch at physical (" &
                       integer'image(physical_x) & ",0), logical cell (" &
                       integer'image(logical_x) & ",0), expected RGB=" &
                       to_hstring(expected_color) & ", observed RGB=" &
                       to_hstring(first_line_samples(best_offset + physical_x)) & "."
                severity failure;

            if first_line_samples(best_offset + physical_x) = x"FFF" then
                white_pixels := white_pixels + 1;
            end if;
            checked_pixels := checked_pixels + 1;
        end loop;

        -- Compare the remaining 479 raster rows using the same measured phase.
        for physical_y in 1 to 479 loop
            wait until rising_edge(VGA_hs) for 40 us;
            assert VGA_hs'event
                report "Timed out while scanning VGA raster row " &
                       integer'image(physical_y) & "."
                severity failure;

            -- Match the sample phase used while capturing the first line:
            -- sample zero is one system clock after HS, then one per pixel.
            for delay_cycle in 1 to (1 + best_offset * SYSTEM_CLOCKS_PER_PIXEL) loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;

            for physical_x in 0 to 639 loop
                logical_x := physical_x / 2;
                logical_y := physical_y / 2;

                if EXPECTED_GRID(logical_y * GRID_WIDTH + logical_x) = '1' then
                    expected_color := x"FFF";
                else
                    expected_color := x"000";
                end if;

                assert VGA_color = expected_color
                    report "VGA pixel mismatch at physical (" &
                           integer'image(physical_x) & "," &
                           integer'image(physical_y) & "), logical cell (" &
                           integer'image(logical_x) & "," &
                           integer'image(logical_y) & "), expected RGB=" &
                           to_hstring(expected_color) & ", observed RGB=" &
                           to_hstring(VGA_color) & "."
                    severity failure;

                if VGA_color = x"FFF" then
                    white_pixels := white_pixels + 1;
                end if;
                checked_pixels := checked_pixels + 1;

                if physical_x < 639 then
                    for subcycle in 1 to SYSTEM_CLOCKS_PER_PIXEL loop
                        wait until rising_edge(clk);
                    end loop;
                    wait for 1 ns;
                end if;
            end loop;
        end loop;

        assert checked_pixels = 640 * 480
            report "The test did not inspect all active VGA pixels."
            severity failure;

        assert white_pixels = EXPECTED_LIVE_CELLS * 4
            report "VGA live-pixel population mismatch after coordinate checks."
            severity failure;

        report "tb_top_level: PASS. All " &
               integer'image(checked_pixels) &
               " active VGA pixels match the independent Conway reference grid. " &
               "Logical live cells=" & integer'image(EXPECTED_LIVE_CELLS) & "."
            severity note;

        stop;
        wait;
    end process;

end test;

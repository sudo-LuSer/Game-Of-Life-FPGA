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
    -- Capture the vertical blanking interval plus the first active lines so
    -- both raster origins can be calibrated from the public sync outputs.
    type calibration_t is array (0 to 45, 0 to 799) of
        std_logic_vector(11 downto 0);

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
        variable calibration_samples : calibration_t;
        variable line_samples : vga_line_t;
        variable candidate_x : natural := 0;
        variable candidate_y : natural := 0;
        variable best_x : natural := 0;
        variable best_y : natural := 0;
        variable offset_matches : natural := 0;
        variable best_matches : natural := 0;
        variable first_active_y : natural := 0;
        variable mismatch_pixels : natural := 0;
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

        -- VGA_vs is registered and may change between horizontal line
        -- boundaries. Capture 46 consecutive lines after vertical sync ends;
        -- this covers the 33-line back porch and enough margin to identify
        -- the first active row without assuming the sync pipeline phase.
        wait until falling_edge(VGA_vs) for 20 ms;
        assert VGA_vs = '0'
            report "VGA vertical synchronization did not start."
            severity failure;

        wait until rising_edge(VGA_vs) for 100 us;
        assert VGA_vs = '1'
            report "VGA vertical synchronization did not end."
            severity failure;

        for captured_y in 0 to 45 loop
            wait until rising_edge(VGA_hs) for 40 us;
            assert VGA_hs'event
                report "Timed out while capturing VGA calibration line " &
                       integer'image(captured_y) & "."
                severity failure;

            -- One sample per 25 MHz pixel: sample 0 is taken one system
            -- clock after HS rises; subsequent samples are four clocks apart.
            for sample_index in 0 to 799 loop
                wait until rising_edge(clk);
                wait for 1 ns;
                calibration_samples(captured_y, sample_index) := VGA_color;

                if sample_index < 799 then
                    for subcycle in 1 to SYSTEM_CLOCKS_PER_PIXEL - 1 loop
                        wait until rising_edge(clk);
                    end loop;
                end if;
            end loop;
        end loop;

        -- Find the first active raster row by searching the captured vertical
        -- back-porch window and the horizontal blanking/active boundary.
        -- An origin is accepted only when all 640 pixels of logical row zero
        -- agree with the independent Conway model.
        for candidate_line in 0 to 45 loop
            for candidate in 0 to 160 loop
                offset_matches := 0;

                for physical_x in 0 to 639 loop
                    logical_x := physical_x / 2;
                    if EXPECTED_GRID(logical_x) = '1' then
                        expected_color := x"FFF";
                    else
                        expected_color := x"000";
                    end if;

                    if calibration_samples(candidate_line, candidate + physical_x) =
                       expected_color then
                        offset_matches := offset_matches + 1;
                    end if;
                end loop;

                if offset_matches > best_matches then
                    best_matches := offset_matches;
                    best_x := candidate;
                    best_y := candidate_line;
                end if;
            end loop;
        end loop;

        assert best_matches = 640
            report "Could not align the first active VGA row to the reference. " &
                   "Best vertical line=" & integer'image(best_y) &
                   ", horizontal sample offset=" & integer'image(best_x) &
                   ", matching samples=" & integer'image(best_matches) &
                   "/640."
            severity failure;

        report "VGA raster origin identified: captured line " &
               integer'image(best_y) & ", sample offset " &
               integer'image(best_x) & "."
            severity note;

        -- Check every active row already present in the calibration buffer.
        first_active_y := 46 - best_y;
        for physical_y in 0 to first_active_y - 1 loop
            for physical_x in 0 to 639 loop
                logical_x := physical_x / 2;
                logical_y := physical_y / 2;

                if EXPECTED_GRID(logical_y * GRID_WIDTH + logical_x) = '1' then
                    expected_color := x"FFF";
                else
                    expected_color := x"000";
                end if;

                if calibration_samples(best_y + physical_y, best_x + physical_x) /=
                   expected_color then
                    if mismatch_pixels < 20 then
                        report "VGA pixel mismatch at physical (" &
                               integer'image(physical_x) & "," &
                               integer'image(physical_y) & "), logical cell (" &
                               integer'image(logical_x) & "," &
                               integer'image(logical_y) & "), expected RGB=" &
                               to_hstring(expected_color) & ", observed RGB=" &
                               to_hstring(calibration_samples(best_y + physical_y,
                                                              best_x + physical_x)) & "."
                            severity note;
                    end if;
                    mismatch_pixels := mismatch_pixels + 1;
                end if;

                if calibration_samples(best_y + physical_y, best_x + physical_x) = x"FFF" then
                    white_pixels := white_pixels + 1;
                end if;
                checked_pixels := checked_pixels + 1;
            end loop;
        end loop;

        -- Continue through the remaining active rows. The last calibration
        -- capture ended near the end of captured line 45; the next HS rising
        -- edge therefore begins captured line 46.
        for physical_y in first_active_y to 479 loop
            wait until rising_edge(VGA_hs) for 40 us;
            assert VGA_hs'event
                report "Timed out while scanning VGA raster row " &
                       integer'image(physical_y) & "."
                severity failure;

            -- Reproduce the calibrated sampling phase relative to HS.
            for delay_cycle in 1 to (1 + best_x * SYSTEM_CLOCKS_PER_PIXEL) loop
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

                if VGA_color /= expected_color then
                    if mismatch_pixels < 20 then
                        report "VGA pixel mismatch at physical (" &
                               integer'image(physical_x) & "," &
                               integer'image(physical_y) & "), logical cell (" &
                               integer'image(logical_x) & "," &
                               integer'image(logical_y) & "), expected RGB=" &
                               to_hstring(expected_color) & ", observed RGB=" &
                               to_hstring(VGA_color) & "."
                            severity note;
                    end if;
                    mismatch_pixels := mismatch_pixels + 1;
                end if;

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

        assert mismatch_pixels = 0
            report "Pixel-level VGA comparison found " &
                   integer'image(mismatch_pixels) &
                   " mismatches. First mismatches are listed above."
            severity failure;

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

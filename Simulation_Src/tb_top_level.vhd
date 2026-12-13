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
--   4. Count white pixels over one complete VGA frame and compare against the
--      reference population (2x horizontal, 2x vertical, 4 system clocks/pixel).
--
-- Dependencies: all RTL modules instantiated by affichage_vga
-- Tool: GHDL / Vivado Simulator, VHDL-2008
--
-- Revision:
-- Revision 1.00 - Full top-level self-checking integration test
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use std.env.all;

entity tb_top_level is
end tb_top_level;

architecture test of tb_top_level is

    constant CLK_PERIOD : time := 10 ns;
    constant CLK_FREQ_HZ : natural := 100_000_000;
    constant TEST_SEED : natural := 19;

    constant GRID_WIDTH  : natural := 320;
    constant GRID_HEIGHT : natural := 240;
    constant GRID_SIZE   : natural := GRID_WIDTH * GRID_HEIGHT;

    -- 640x480 active video is generated from a 320x240 framebuffer.
    -- Each logical cell therefore contributes 2x2 VGA pixels, each held
    -- for four 100-MHz system clocks.
    constant FRAME_CLOCKS : natural := 4 * 800 * 525;
    constant SYSTEM_CLOCKS_PER_CELL : natural := 16;

    type grid_t is array (0 to GRID_SIZE - 1) of std_logic;

    function reference_live_cells(seed_value : natural) return natural is
        variable previous_grid : grid_t := (others => '0');
        variable state_reg : unsigned(16 downto 0) :=
            to_unsigned(seed_value, 17);
        variable feedback : std_logic;
        variable x_pos : integer;
        variable y_pos : integer;
        variable neighbor_x : integer;
        variable neighbor_y : integer;
        variable neighbor_total : natural;
        variable address : natural;
        variable live_total : natural := 0;
    begin
        -- Reproduce the documented 17-bit LFSR initialization stream.
        for cell in 0 to GRID_SIZE - 1 loop
            if std_logic_vector(state_reg(3 downto 0)) = "0000" then
                previous_grid(cell) := '1';
            else
                previous_grid(cell) := '0';
            end if;

            feedback := state_reg(16) xor state_reg(13);
            state_reg := state_reg(15 downto 0) & feedback;
        end loop;

        -- Independent Conway reference model for the first generation.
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
                    live_total := live_total + 1;
                end if;
            end loop;
        end loop;

        return live_total;
    end function;

    constant EXPECTED_LIVE_CELLS : natural :=
        reference_live_cells(TEST_SEED);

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
        variable white_clock_samples : natural := 0;
        variable horizontal_sync_pulses : natural := 0;
        variable previous_hsync : std_logic := '1';
        variable frame_cycle : natural;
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
        -- into the generation-copy phase.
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

        -- Start counting at a VGA frame boundary, after the first complete
        -- framebuffer update. The design is in WAIT_VGA, so the image is stable.
        wait until falling_edge(VGA_vs) for 20 ms;
        assert VGA_vs = '0'
            report "VGA vertical synchronization did not start a frame."
            severity failure;

        previous_hsync := VGA_hs;
        white_clock_samples := 0;
        horizontal_sync_pulses := 0;

        for frame_cycle in 1 to FRAME_CLOCKS loop
            wait until rising_edge(clk);
            wait for 1 ns;

            if VGA_color = x"FFF" then
                white_clock_samples := white_clock_samples + 1;
            elsif VGA_color /= x"000" then
                assert false
                    report "Unexpected RGB value on the monochrome VGA output."
                    severity failure;
            end if;

            if previous_hsync = '1' and VGA_hs = '0' then
                horizontal_sync_pulses := horizontal_sync_pulses + 1;
            end if;
            previous_hsync := VGA_hs;
        end loop;

        assert horizontal_sync_pulses >= 520
            report "VGA horizontal sync did not produce a complete frame."
            severity failure;

        assert white_clock_samples =
               EXPECTED_LIVE_CELLS * SYSTEM_CLOCKS_PER_CELL
            report "End-to-end VGA population mismatch. Expected " &
                   integer'image(EXPECTED_LIVE_CELLS) &
                   " live cells (" &
                   integer'image(EXPECTED_LIVE_CELLS * SYSTEM_CLOCKS_PER_CELL) &
                   " white system-clock samples), observed " &
                   integer'image(white_clock_samples) & "."
            severity failure;

        report "tb_top_level: initialization, full generation, framebuffer update " &
               "and VGA frame verification passed. Live cells=" &
               integer'image(EXPECTED_LIVE_CELLS) & "."
            severity note;

        stop;
        wait;
    end process;

end test;

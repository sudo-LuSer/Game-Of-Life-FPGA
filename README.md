# Conway's Game of Life on FPGA

[![VHDL CI](https://github.com/sudo-LuSer/Game-Of-Life-FPGA/actions/workflows/vhdl-ci.yml/badge.svg?branch=main)](https://github.com/sudo-LuSer/Game-Of-Life-FPGA/actions/workflows/vhdl-ci.yml)

A VHDL implementation of Conway's Game of Life featuring a 320 × 240 logical grid, generation buffering, interactive cell editing, and VGA output.

The design is organized around a synchronous memory datapath controlled by a finite-state machine. It separates the generation being read from the generation being updated, so every cell in a generation is evaluated against the same previous-generation state.

## Features

- **Conway's cellular automaton:** birth, survival, and death rules implemented in synchronous RTL.
- **320 × 240 logical grid:** one bit per cell in the simulation memory.
- **Generation buffering:** a working grid and a reference copy keep neighbour reads independent from cell updates.
- **Neighbour counting:** sequential scan of the eight surrounding positions; positions outside the grid are ignored (fixed boundaries, no wrap-around).
- **VGA output:** 640 × 480 VGA timing with a 12-bit RGB output. The top-level design is configured for a 100 MHz input clock and a 25 MHz pixel clock.
- **Interactive editing:** directional buttons move a cursor; the center button toggles the selected cell. Switch `sw(0)` selects edit mode.
- **Pseudo-random initialization:** a 17-bit LFSR initializes the grid, with an approximate initial live-cell probability of 1/16.
- **Generation pacing:** the update controller requests a new generation at 2 Hz by default.
- **Debug outputs:** LEDs expose the controller state and initialization/update status.

## Architecture

The top-level entity is `affichage_vga`.

```mermaid
flowchart TD
    LFSR["17-bit LFSR"] --> INIT["Grid initialization"]
    INIT --> WORK["Working RAM"]
    WORK --> COPY["Generation copy"]
    COPY --> REF["Reference RAM"]
    REF --> N["Neighbour counter"]
    REF --> CELL["Current-cell read"]
    N --> RULE["Conway rule evaluation"]
    CELL --> RULE
    RULE --> WR["Cell write-back"]
    WR --> WORK
    WORK --> COLOR["Cell-to-RGB conversion"]
    COLOR --> VGA["VGA framebuffer/controller"]
    VGA --> OUT["640 × 480 RGB output"]
    EDIT["Button-based editor"] --> WORK
```

A generation follows this sequence:

1. **Copy:** snapshot the current grid into the reference RAM.
2. **Count neighbours:** read the eight valid neighbours of the current cell from the reference RAM.
3. **Read current cell:** allow one synchronous RAM cycle to fetch the cell being evaluated.
4. **Evaluate:** register the next cell state using Conway's rules.
5. **Write back:** write the registered result to the working RAM in a separate FSM state.
6. **Display:** scan the updated grid and transfer its pixels to the VGA framebuffer.

The explicit read, evaluate, and write stages are important: the reference grid must remain unchanged during a generation, and the working RAM must not capture a stale, previous-cycle result.

## Repository layout

```text
.
├── README.md
├── .github/
│   └── dependabot.yml
├── Sources/
│   ├── affichage_vga.vhd          # Top-level design and module integration
│   ├── FSM.vhd                    # Main control FSM
│   ├── Ram.vhd                    # Working grid RAM
│   ├── RAM_copy.vhd               # Previous-generation reference RAM
│   ├── neighbor_count.vhd         # Eight-neighbour scan
│   ├── verif_cellule.vhd          # Registered Conway rule evaluation
│   ├── compteur_game.vhd          # Logical-grid traversal
│   ├── Copy.vhd                   # Generation-copy address/control logic
│   ├── address_counter.vhd        # VGA framebuffer write address generator
│   ├── VGA_bitmap_320x240.vhd     # VGA timing and framebuffer
│   ├── conversion_bit_pixel.vhd   # Cell state to RGB conversion
│   ├── LFSR.vhd                   # 17-bit pseudo-random generator
│   ├── lfsr_init.vhd              # Random grid initialization control
│   ├── compteur_Seed.vhd          # LFSR seed counter
│   ├── Gest_Freq.vhd              # Generation update-rate control
│   ├── game_edit.vhd              # Interactive grid editor
│   └── Reg_Button.vhd             # Button rising-edge pulse
└── Simulation_Src/
    ├── tb_LFSR.vhd
    ├── tb_cell.vhd
    ├── tb_verif_cellule.vhd       # Self-checking Conway rule test
    ├── tb_game_edit.vhd           # Cursor bounds and cell-toggle test
    ├── tb_neighbor_count.vhd      # Synchronous RAM neighbour-count verification
    └── tb_top_level.vhd           # Full initialization-to-VGA integration test
    ├── tb_cmptr_addr.vhd
    ├── tb_fsm.vhd
    └── tb_top_level.vhd
```

## Hardware interface

The top-level entity exposes the following interfaces:

| Port | Description |
|---|---|
| `clk` | System clock (configured for 100 MHz) |
| `raz` | Synchronous active-high reset |
| `btnu`, `btnd`, `btnl`, `btnr` | Cursor movement |
| `btnc` | Toggle the selected cell |
| `sw(0)` | Enter/leave edit mode |
| `VGA_hs`, `VGA_vs` | VGA horizontal and vertical sync |
| `VGA_color[11:0]` | 12-bit RGB video output |
| `led[8:0]` | Controller and status indicators |

The RTL repository does not currently include a board-specific constraints file (`*.xdc`) or a Vivado project file. Clock, button, switch, LED, and VGA pin assignments must therefore be supplied for the target FPGA board.

## Build and simulation

The source files are provided as VHDL rather than as a preconfigured FPGA project.

### Vivado project setup

1. Create an RTL project for the target FPGA device.
2. Add the VHDL files in `Sources/` as design sources.
3. Set `affichage_vga` as the top-level module.
4. Add the appropriate board-specific `*.xdc` constraints, including the 100 MHz clock and VGA interface.
5. Add the desired testbench from `Simulation_Src/` as a simulation source and select its corresponding testbench entity.
6. Run behavioral simulation before synthesis and implementation.

### Focused functional test

The `tb_top_level.vhd` testbench instantiates the actual `affichage_vga` top level with a deterministic LFSR seed. It independently computes the expected first-generation population, waits for initialization, the full grid update and VGA framebuffer transfer, then counts white samples over a complete VGA frame and compares them with the reference result. The dedicated `tb_neighbor_count.vhd` is a self-checking verification environment for the critical neighbour scanner. It tests all eight offsets independently, every count from zero to eight, synchronous RAM read latency, the four corners, four edges, fixed (non-toroidal) boundaries, invalid centre coordinates, the one-cycle completion pulse, and CE-abort recovery. The `tb_verif_cellule.vhd` testbench checks all nine possible neighbour counts for both a dead and a live cell:

- A dead cell becomes alive with exactly three live neighbours.
- A live cell remains alive with two or three live neighbours.
- All other cases result in a dead cell.

The conversion testbench `tb_cell.vhd` checks the dead/live RGB mapping. The top-level testbench currently provides clock and reset stimulus; it is a simulation scaffold rather than a complete end-to-end assertion-based verification environment.

## Design assumptions and limitations

- The logical grid is finite: the eight-neighbour count ignores coordinates outside the 320 × 240 grid.
- The LFSR provides pseudo-random initialization; it is not a cryptographic random source.
- `Reg_Button` produces a rising-edge pulse. It is not a mechanical-switch debounce circuit.
- The VGA controller expects an input clock compatible with its configured pixel-clock divider. The top-level instance uses 100 MHz.
- Board-level pin mapping and timing closure must be validated for the selected FPGA and display hardware.

## License

No license file is currently included in this repository. Unless a license is added, reuse and redistribution remain subject to the repository owner's permission.

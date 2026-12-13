# Conway's Game of Life on FPGA

[![VHDL CI](https://github.com/sudo-LuSer/Game-Of-Life-FPGA/actions/workflows/vhdl-ci.yml/badge.svg?branch=main)](https://github.com/sudo-LuSer/Game-Of-Life-FPGA/actions/workflows/vhdl-ci.yml)

A VHDL implementation of Conway's Game of Life for FPGA, featuring a 320 × 240 logical grid, generation buffering, interactive cell editing, and VGA output.

The design uses a synchronous memory datapath controlled by a finite-state machine (FSM). It separates the generation being read from the generation being updated, ensuring that every cell is evaluated against the same previous-generation state.

## Features

- **Conway's cellular automaton:** birth, survival, and death rules implemented in synchronous RTL.
- **320 × 240 logical grid:** one bit per cell in the simulation memory.
- **Generation buffering:** a working grid and a reference copy keep neighbour reads independent from cell updates.
- **Neighbour counting:** sequential scan of the eight surrounding positions; positions outside the grid are ignored (fixed boundaries, no wrap-around).
- **VGA output:** 640 × 480 active video with a 12-bit RGB output. The top-level design uses a 100 MHz system clock and a 25 MHz pixel clock.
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

The VGA framebuffer write coordinates are delayed to match the registered output of the working-grid RAM. This keeps each pixel value associated with the logical cell from which it was read.

## Repository layout

```text
.
├── .github/
│   ├── dependabot.yml
│   └── workflows/
│       └── vhdl-ci.yml
├── Sources/
│   ├── affichage_vga.vhd
│   ├── FSM.vhd
│   ├── Ram.vhd
│   ├── RAM_copy.vhd
│   ├── neighbor_count.vhd
│   ├── verif_cellule.vhd
│   ├── compteur_game.vhd
│   ├── Copy.vhd
│   ├── address_counter.vhd
│   ├── vga_bitmap_320x240.vhd
│   ├── conversion_bit_pixel.vhd
│   ├── LFSR.vhd
│   ├── lfsr_init.vhd
│   ├── compteur_Seed.vhd
│   ├── Gest_Freq.vhd
│   ├── game_edit.vhd
│   └── Reg_Button.vhd
└── Simulation_Src/
    ├── tb_LFSR.vhd
    ├── tb_cell.vhd
    ├── tb_cmptr_addr.vhd
    ├── tb_fsm.vhd
    ├── tb_game_edit.vhd
    ├── tb_neighbor_count.vhd
    ├── tb_top_level.vhd
    └── tb_verif_cellule.vhd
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

## Build and verification

The repository provides VHDL sources and a GHDL-based continuous-integration workflow. It does not include a preconfigured Vivado project.

### Vivado project setup

1. Create an RTL project for the target FPGA device.
2. Add the VHDL files in `Sources/` as design sources.
3. Set `affichage_vga` as the top-level module.
4. Add board-specific `*.xdc` constraints, including the 100 MHz clock and VGA interface.
5. Add the desired testbench from `Simulation_Src/` as a simulation source and select its corresponding testbench entity.
6. Run behavioral simulation before synthesis and implementation.

### Automated functional tests

The workflow in `.github/workflows/vhdl-ci.yml` runs the self-checking testbenches on pushes and pull requests using GHDL.

| Testbench | Verification scope |
|---|---|
| `tb_verif_cellule.vhd` | All nine neighbour counts for both a dead and a live cell (18 rule checks). |
| `tb_game_edit.vhd` | Cursor limits and cell-toggle behavior. |
| `tb_neighbor_count.vhd` | All eight neighbour offsets, counts 0–8, synchronous RAM latency, corners, edges, finite boundaries, invalid coordinates, completion, and abort/restart behavior (31 scenarios). |
| `tb_cell.vhd` | Dead/live cell-to-RGB conversion. |
| `tb_top_level.vhd` | End-to-end initialization, generation copy, one complete Conway update, framebuffer transfer, and pixel-accurate VGA output verification. |

The top-level test instantiates the actual `affichage_vga` design and uses a deterministic LFSR seed (19). It constructs an independent reference grid and calculates the next generation using Conway's rules with finite boundaries. It then identifies the active raster origin from the exported VGA synchronization signals and compares **all 307,200 active VGA pixels** against the reference grid. Each logical cell is expected to occupy a 2 × 2 block of physical pixels. The reference generation contains 3,840 live logical cells for this seed.

The pixel comparison checks the spatial position of every cell, not merely the total number of live pixels. Any discrepancy reports the physical pixel coordinate, logical cell coordinate, and expected/observed RGB values.

## Design assumptions and limitations

- The logical grid is finite: the eight-neighbour count ignores coordinates outside the 320 × 240 grid.
- The LFSR provides pseudo-random initialization; it is not a cryptographic random source.
- `Reg_Button` produces a rising-edge pulse. It is not a mechanical-switch debounce circuit.
- The VGA controller expects an input clock compatible with its configured pixel-clock divider. The top-level instance uses 100 MHz.
- Board-level pin mapping, synthesis, timing closure, and physical display behavior must be validated for the selected FPGA and display hardware. No board-specific constraints or implementation results are provided in this repository.

## License

No license file is currently included in this repository. Unless a license is added, reuse and redistribution remain subject to the repository owner's permission.

# E20 Computer on FPGA

A standalone, bare-metal **16-bit E20 computer system** implemented in Verilog on a **Digilent Basys 3 FPGA** (`XC7A35T-1CPG236C`). It includes a real-time **VGA text editor**, an on-board **two-pass resident assembler**, a **hexdump viewer**, and a **single-cycle E20 CPU core** with live architectural state and execution tracing—no host PC required after flashing.

## Demo Video

> **\[PLACEHOLDER\]** — *Hardware demo video coming soon (waiting on replacement Basys 3 board).*

## Table of Contents

* [Overview & Features](#overview--features)

* [System Architecture](#system-architecture)

* [E20 Display & Compute FSM Diagrams](#e20-display--compute-fsm-diagrams)

* [Display Frames & Controls](#display-frames--controls)

* [E20 ISA & Grammar](#e20-isa--grammar)

* [Hardware & Bill of Materials](#hardware--bill-of-materials)

* [Pinout & Configuration](#pinout--configuration)

* [Build & Flash Instructions](#build--flash-instructions)

* [Verification & Simulation Results](#verification--simulation-results)

* [Challenges & Lessons Learned](#challenges--lessons-learned)

* [References](#references)

## Overview & Features

* **16-bit E20 Processor (`e20_cpu.v`)**: Executes the full E20 instruction set (`add`, `sub`, `or`, `and`, `slt`, `jr`, `slti`, `lw`, `sw`, `jeq`, `addi`, `j`, `jal`, plus pseudo-instructions `movi`, `nop`, `halt` and `.fill` directives) across 8 registers (`$0`–`$7`, with `$0` hardwired to `0`) and 8,192 × 16-bit words of unified RAM (`e20_memfile`).

* **On-Board Resident Assembler (`resident_asm.v`)**: Lexes, parses, resolves labels, and encodes E20 assembly directly from the character buffer into RAM using a reduced, $\varepsilon$-free, cycle-free LL(1) grammar, reporting lexical, syntax, and symbol errors.

* **Interactive VGA Text Editor (`display_fsm.v`, `char_bufr.v`, `vga_renderer.v`)**: 640×480 @ 60 Hz (25 MHz pixel clock) neon-green-on-black terminal display supporting real-time typing, backspace, arrow-key cursor navigation, and vertical viewport scrolling across a 9,600-byte inferred Dual-Port BRAM page buffer.

* **PS/2 Keyboard Interface (`ps2_rx.v`, `scan_to_ascii.v`)**: Synchronizes and decodes 11-bit PS/2 serial frames from a Perixx membrane keyboard via a Pmod adapter on header **JC**.

* **Quad SPI Boot Persistence**: Packaged as a compressed `SPIx4` configuration file (`e20.mcs`) so the computer boots straight into the Bootup → Start → Menu sequence on power-up.

## System Architecture

[![Click to read module descriptions](https://github.com/Pitfalls-100/e20-computer/blob/main/e20-design/E20%20Phase%201%20Datapath%20Diagram.png)](https://github.com/Pitfalls-100/e20-computer/blob/main/e20-design/E20%20Phase%201%20Datapath%20Component%20Descriptions.txt)

> **\[PLACEHOLDER\]** — *Phase 2 (Compute) high-level block diagram will be added here.*

### Key Submodules (`e20.v`)

| Module | Role | 
| ----- | ----- | 
| `vga_ctrl` | Generates VESA 640×480 @ 60 Hz `hsync`, `vsync`, `video_on`, and `(pixel_x, pixel_y)` coordinates from the divided 25 MHz clock (`BUFG`). | 
| `ps2_rx` / `scan_to_ascii` | Synchronizes the asynchronous PS/2 clock, extracts 8-bit scancodes, filters unsupported keys, and emits ASCII codes + control keys (`Enter`, `Esc`, `Backspace`, arrows). | 
| `display_fsm` | Top-level Moore FSM managing UI transitions (`BOOTUP`, `START`, `MENU`, `SOURCE`, `ASM`, `HEXDUMP`, `CPU`), cursor logic, and assembler/CPU handshakes. | 
| `char_bufr` | Inferred simple Dual-Port BRAM (9,600 bytes, 14-bit address) storing user-editable E20 source text. | 
| `resident_asm` | Two-pass on-FPGA assembler reading `char_bufr` and writing encoded 16-bit machine words to `e20_memfile` (`MAX_SYMBLS = 32`). | 
| `e20_memfile` | Unified 8,192 × 16-bit RAM (13-bit address) shared between the assembler, CPU instruction fetch, CPU data memory, and hexdump viewer. | 
| `e20_cpu` | Single-cycle E20 datapath core that executes assembled programs and logs per-instruction execution traces (PC, `$0`–`$7`, control signals) to the display FSM. | 
| `vga_renderer` | Renders static UI frames, dynamic editor text, assembler status, hexdump, and CPU trace tables using an 8×8 ASCII Font ROM and 1-cycle BRAM delay registers. | 

## E20 Display & Compute FSM Diagrams

> **\[PLACEHOLDER\]** — *Essential FSM state diagrams for both Phase 1 (Display) and Phase 2 (Compute) components will be added here.*

## Display Frames & Controls

Upon power-on, the system cycles through the **Bootup Frame** and automatically transitions into the **Start Frame**:

| Frame | Description | Navigation | 
| ----- | ----- | ----- | 
| **Bootup** | Power-on initialization screen | Auto → `Start` | 
| **Start** | Centered *"Welcome to the E20 Computer!"* | `Enter` (`0x5A`) → `Menu` | 
| **Menu** | Navigation hub (`1: Edit Source`, `2: Assemble Source`, `3: Run Source`) | `1` (`0x16`) → `Source`, `2` → `ASM`, `3` → `CPU`, `Esc` (`0x76`) → `Start` | 
| **Source** | Real-time 60-line editable viewport backed by `char_bufr` | Typing / arrows / `Backspace`, `Esc` → `Menu` | 
| **ASM** | Runs `resident_asm` and displays status (*"Assembling source..."* -> *"Error!"* / *"Done!"*) | `Enter` → `Hexdump`, `Esc` → `Menu` | 
| **Hexdump** | Displays assembled 16-bit machine code words from RAM in hex | `Esc` → `Menu` | 
| **CPU** | Live execution trace (`PC`, `$0`–`$7`, datapath control signals) | `Esc` → `Menu` | 

## E20 ISA & Grammar

The assembler is built around a informal, reduced, $\varepsilon$-free, cycle-free LL(1) context-free grammar $G = (N, T, S, P)$ (see [`E20 Grammar.txt`](https://github.com/Pitfalls-100/e20-computer/blob/main/e20-docs/E20%20Grammar.txt)):

* **R-Type**: `add`, `sub`, `or`, `and`, `slt`

* **I-Type**: `slti`, `jeq`, `addi` (7-bit signed immediate)

* **J-Type**: `jr $reg`, `j imm`, `jal imm` (13-bit absolute address)

* **M-Type**: `lw`, `sw` (`imm($regAddr)`)

* **Pseudo-Instructions & Directives**: `movi`, `nop`, `halt`, `.fill imm`

## Hardware & Bill of Materials

| Qty | Component | Notes | 
| ----- | ----- | ----- | 
| 1 | Digilent Basys 3 FPGA Board | Artix-7 `XC7A35T-1CPG236C`, Rev. B/C | 
| 1 | Micro-USB Cable | Power & JTAG/QSPI programming (`J4`) | 
| 1 | Anker Power Bank | Portable standalone power supply | 
| 1 | usangreen USB to Barrel Cable | Power connection from the Anker Power Bank to the board | 
| 1 | VGA Monitor + Cable | 640×480 @ 60 Hz (Acer VGA-only monitor) | 
| 1 | PS/2 Membrane Keyboard | Perixx PS/2 keyboard | 
| 1 | PS/2 Pmod Adapter | Connected to Pmod Header **JC** (`JC1`/`JC3`) | 

## Pinout & Configuration

All I/O pins are constrained to `LVCMOS33` in `e20.xdc`:

* **Clock (`clk`)**: `W5` (100 MHz oscillator, divided by 4 via `BUFG` → `clk25MHz`)

* **Reset (`btnC`)**: `U18` (Center pushbutton)

* **PS/2 Pmod (Header JC)**: `PS2Data` → `K17` (`JC1`, `PULLUP true`), `PS2Clk` → `N17` (`JC3`, `PULLUP true`)

* **VGA**: `vgaRed[3:0]` (`G19, H19, J19, N19`), `vgaGreen[3:0]` (`J17, H17, G17, D17`), `vgaBlue[3:0]` (`N18, L18, K18, J18`), `Hsync` (`P19`), `Vsync` (`R19`)

* **QSPI Flash Options**: `BITSTREAM.GENERAL.COMPRESS TRUE`, `BITSTREAM.CONFIG.CONFIGRATE 33`, `CONFIG_MODE SPIx4`

## Build & Flash Instructions

1. Read and run [`e20-computer.tcl`](https://github.com/Pitfalls-100/e20-computer/blob/main/e20-computer.tcl) first

2. Open the project in **Vivado** and confirm the target device is set to **`xc7a35tcpg236-1`** (Basys 3).

3. Ensure `e20.xdc` is enabled for Synthesis and Implementation.

4. Click **Generate Bitstream** to produce `e20-computer.runs/impl_1/e20.bit`.

5. Generate the Quad SPI memory configuration file (`e20.mcs`) in the Vivado Tcl Console:

   ```
   write_cfgmem -format mcs -size 4 -interface SPIx4 -loadbit {up 0x00000000 ".../e20-computer/e20-computer.runs/impl_1/e20.bit"} -force -file ".../e20-computer/e20.mcs"
   
   ```

6. To flash for power-cycle persistence:

   * Set jumper **`JP1`** on the Basys 3 to **`QSPI`**.

   * Open **Hardware Manager** → right-click the FPGA → **Add Configuration Memory Device** → select **`s25fl032p-spi-x1_x2_x4`**.

   * Load `e20.mcs` and click **OK** to program.

## Verification & Simulation Results

The complete end-to-end testbench (`BOOTUP → START → MENU → SOURCE → ASM → HEXDUMP → CPU`) was verified with a 28-line (2,175-byte) E20 program exercising the full instruction set:

* **Assembler**: `done=1`, `err_lex=0`, `err_syn=0`, `err_sym=0`, `word_count=20`

* **CPU Execution**: Halted cleanly at `PC=0x0010` (`4010`, self-jump) with `trace_count=16`

* **Final GPR State**:

  ```
  $1 = 0006   $2 = 0003   $3 = 0001   $4 = 0008
  $5 = 0008   $6 = 0001   $7 = 000D
  
  ```

## Challenges & Lessons Learned

* **Integrating Phase 1 (Display) & Phase 2 (Compute) Datapaths**: Bringing in the Phase 2 compute components (`resident_asm`, `e20_memfile`, `e20_cpu`) required refactoring core Phase 1 modules—most notably turning `display_fsm.v` into a sequential (synchronous) interface for the source character buffer and relocating all combinational static frame painting into `vga_renderer.v`. *Lesson:* Decoupling state/memory handshakes from pixel rendering makes it much easier to expand a bare-metal system without complicating its control logic.

* **Designing Clean & Useful Display Frames**: Presenting assembler output and CPU execution state in a readable format forced several UI revisions compared to the original Phase 1 plan. In particular, the **Hexdump Frame** had to be added to the display datapath to inspect assembled machine code in memory without cluttering the **ASM Frame**, and the **CPU Frame** evolved to show live execution traces rather than the layout originally envisioned in Phase 1. *Lesson:* Treat embedded terminal UI as an iterative design problem—dedicate separate frames when a view starts competing for screen real estate.

* **Vivado Target Part Mismatch (`[Common 17-69]` & `DRC NSTD-1`)**: After temporarily demoing Phase 1 on a Nexys A7 (`xc7a100tcsg324-1`), returning to the Basys 3 constraints file (`e20.xdc`) triggered `DRC NSTD-1` and invalid package pin errors (`G19`, `H19`, `P19`, etc.). *Lesson:* Always verify **Project Settings → Project device** (`xc7a35tcpg236-1`) when switching between FPGA boards, since Vivado drops unrecognized pin constraints silently before failing bitstream generation.

* **BRAM Read Latency & VGA Timing Alignment**: Inferred Block RAM (`char_bufr` and Font ROM) introduces a 1-cycle synchronous read delay, which initially caused pixel-column misalignment against `pixel_x`/`pixel_y` and `hsync`/`vsync`. *Lesson:* Adding matching pipeline delay registers inside `vga_renderer` keeps synchronization signals and glyph bitmaps locked to the exact same pixel cycle.

* **PS/2 Clock Domain Crossing**: The Perixx keyboard clock (`PS2Clk`) is asynchronous to the FPGA's 25 MHz system clock. *Lesson:* Sampling `PS2Clk` through a shift/delay-register edge detector in `ps2_rx` cleanly prevents metastability and missed scancodes without needing an extra clock domain.

## References

### Verilog (& C++) Single-Cycle E20 CPU Implementation

* The Complete Computer Specification: *E20 Official Manual* — Jeff Epstein

* A Simple Guide for Verilog Programming: *Quick Reference for Verilog HDL* — Rajeev Madhavan

* Implementing the GPRs: *"Exploring Register Files"* — Mark Seminatore, FPGA Coding (Website)

* Getting Ready to Build the Project: *Basys 3 Reference Manual* — Digilent

### Verilog (& C++) Two-Pass Resident Assembler Implementation

* How an assembler works: *Assemblers and Loaders* — David Salomon

* Grammar theory: Compilers and Compiler Generators — P.D. Terry

* Hardware implementation: *“How do CPUs read machine code?”* — Ben Eater (YouTube)

* Imperative Implementation: *“Making a custom assembler for my custom CPU”* — misterbob (YouTube)

### Verilog VGA Text Editor Implementation

* Inspiration & Reference for the VGA Text Editor: *"terminal-txt-editor"* — NazaninAzhdari (GitHub Project)

* Tips for all parts of the Phase 1 Datapath: *Basys 3 Reference Manual* — Digilent

* How VGA works in HDL: *Lab 10* — BYU ECEn 320 Course (GitHub Pages)

* VGA in Verilog: *"VGA Text Generation on the Basys 3 FPGA Using Verilog"* — FPGA Dude, FPGA Discovery (YouTube)

* PS/2 Protocol Overview: *"So how does a PS/2 keyboard interface work?"* — Ben Eater (YouTube)

* Display Integration: *"\[030\] VGA Text Mode! (Part 2) - Building a GPU From Scratch"* — rj45 Creates (YouTube)

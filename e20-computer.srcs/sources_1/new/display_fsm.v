`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls100
// 
// Create Date: 11/30/2026 12:37:01 PM
// Design Name: 
// Module Name: display_fsm
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A finite state machine that function as a multi-module
//              interfacing controller for the source character buffer
//              (essentially it controls all of the relevant data for
//              the synchronous dynamic frames: ASM, HEX, and CPU)
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module display_fsm #(
    parameter CHARS_NUM      = 80,
    parameter LINES_NUM      = 120,
    parameter COL_BIT_WIDTH  = 7,
    parameter ROW_BIT_WIDTH  = 7,
    parameter BUFR_BIT_WIDTH = 14,
    parameter BUFR_SIZE      = 9600
)(
    input  wire                        clk25MHz,
    input  wire                        reset,
    input  wire [7:0]                  scancode,
    input  wire [7:0]                  ASCII_char,
    input  wire                        key_is_valid,
    output reg                         write_en,
    output reg  [BUFR_BIT_WIDTH - 1:0] write_addr,
    output reg  [7:0]                  ASCII_code_write,
    output wire [2:0]                  display_state,
    output wire [COL_BIT_WIDTH - 1:0]  glyph_pix_col,
    output wire [ROW_BIT_WIDTH - 1:0]  glyph_pix_row,
    output reg  [6:0]                  viewport_scroll_top_row,

    // Inputs from resident_asm write port (for capturing hex dump)
    input  wire                        asm_ram_we,
    input  wire [12:0]                 asm_ram_addr,
    input  wire [15:0]                 asm_ram_wdata,

    // Assembler signals
    input  wire                        asm_busy,
    input  wire                        asm_done,
    input  wire                        asm_err_lex,
    input  wire                        asm_err_syntax,
    input  wire                        asm_err_symbol,
    input  wire [12:0]                 asm_word_count,
    output reg                         asm_start,

    // Latched assembler status outputs for vga_renderer
    output reg                         lat_err_lex,
    output reg                         lat_err_syntax,
    output reg                         lat_err_symbol,
    output reg  [12:0]                 lat_word_count,

    // Combinational read port for HEXDUMP rendering in vga_renderer
    input  wire [6:0]                  dump_rd_addr,
    output wire [15:0]                 dump_rd_data,

    // CPU control & trace capture interface
    output reg                         cpu_start,
    input  wire                        cpu_trace_we,
    input  wire [152:0]                cpu_trace_data,

    // Combinational read port for CPU trace rendering in vga_renderer
    input  wire [6:0]                  trace_rd_addr,
    output wire [152:0]                trace_rd_data,
    output reg  [6:0]                  trace_count
    );

    localparam NUM_VIEWPORT_LINES = 7'd59;

    localparam BOOTUP  = 3'd0;
    localparam START   = 3'd1;
    localparam MENU    = 3'd2;
    localparam SOURCE  = 3'd3;
    localparam ASM     = 3'd4;
    localparam HEXDUMP = 3'd5;
    localparam CPU     = 3'd6;

    // HEXDUMP capture memory
    localparam DUMP_DEPTH = 128;
    reg [15:0] dump_mem [0:DUMP_DEPTH-1];
    assign dump_rd_data = dump_mem[dump_rd_addr];

    // CPU trace capture memory (128 executed instructions)
    localparam TRACE_DEPTH = 128;
    reg [152:0] trace_mem [0:TRACE_DEPTH-1];
    assign trace_rd_data = trace_mem[trace_rd_addr];

    reg asm_finished;

    // EOT (8'h04) auto-save tracking
    reg [BUFR_BIT_WIDTH - 1:0] max_written_addr;
    reg [BUFR_BIT_WIDTH - 1:0] eot_addr;
    reg                        has_written;
    reg                        eot_valid;

    // Current cursor linear address in char_bufr
    wire [BUFR_BIT_WIDTH - 1:0] cur_addr = (cursor_row * CHARS_NUM) + cursor_col;

    // 3.0-second bootup timer at 25 MHz (75,000,000 cycles)
    localparam BOOT_DURATION = 27'd75_000_000;
    reg [26:0] boot_timer;

    reg [2:0] state;
    reg [2:0] next_state;

    reg [COL_BIT_WIDTH - 1:0] cursor_col = 0;
    reg [ROW_BIT_WIDTH - 1:0] cursor_row = 0;

    // Bootup duration counter
    always @(posedge clk25MHz) begin
        if (reset || state != BOOTUP) begin
            boot_timer <= 27'd0;
        end else if (boot_timer < BOOT_DURATION) begin
            boot_timer <= boot_timer + 27'd1;
        end
    end

    // Next-state logic
    always @(*) begin
        case (state)
            BOOTUP: begin
                if (boot_timer >= BOOT_DURATION || (key_is_valid && scancode == 8'h5a))
                    next_state = START;
                else
                    next_state = BOOTUP;
            end

            START: begin
                if (key_is_valid && scancode == 8'h5A) /* Enter key */
                    next_state = MENU;
                else
                    next_state = START;
            end

            MENU: begin
                if (key_is_valid && scancode == 8'h16)      /* 1 key */
                    next_state = SOURCE;
                else if (key_is_valid && scancode == 8'h1E) /* 2 key */
                    next_state = ASM;
                else if (key_is_valid && scancode == 8'h26) /* 3 key */
                    next_state = CPU;
                else if (key_is_valid && scancode == 8'h76) /* Esc key */
                    next_state = START;
                else
                    next_state = MENU;
            end

            ASM: begin
                if (!asm_busy && asm_finished) begin
                    if (key_is_valid && scancode == 8'h76) /* Esc key */
                        next_state = MENU;
                    else if (key_is_valid && scancode == 8'h5A /* Enter key */ &&
                             !(lat_err_lex || lat_err_syntax || lat_err_symbol))
                        next_state = HEXDUMP;
                    else
                        next_state = ASM;
                end else begin
                    next_state = ASM;
                end
            end

            HEXDUMP: begin
                if (key_is_valid && scancode == 8'h76) /* Esc key */
                    next_state = MENU;
                else
                    next_state = HEXDUMP;
            end

            CPU: begin
                if (key_is_valid && scancode == 8'h76) /* Esc key */
                    next_state = MENU;
                else
                    next_state = CPU;
            end

            SOURCE: begin
                if (key_is_valid && scancode == 8'h76) /* Esc key */
                    next_state = MENU;
                else
                    next_state = SOURCE;
            end

            default: next_state = state;
        endcase
    end

    // Sequential state control
    always @(posedge clk25MHz) begin
        if (reset)
            state <= BOOTUP;
        else
            state <= next_state;
    end

    // Sequential control logic
    always @(posedge clk25MHz) begin
        write_en  <= 1'b0;
        asm_start <= 1'b0;
        cpu_start <= 1'b0;

        if (reset) begin
            cursor_row       <= 0;
            cursor_col       <= 0;
            asm_finished     <= 1'b0;
            lat_err_lex      <= 1'b0;
            lat_err_syntax   <= 1'b0;
            lat_err_symbol   <= 1'b0;
            lat_word_count   <= 13'd0;
            trace_count      <= 7'd0;
            max_written_addr <= {BUFR_BIT_WIDTH{1'b0}};
            eot_addr         <= {BUFR_BIT_WIDTH{1'b0}};
            has_written      <= 1'b0;
            eot_valid        <= 1'b0;
        end else if (next_state != state) begin
            if (state == SOURCE && next_state == MENU) begin
                // Auto-insert EOT (8'h04) just past the highest written byte
                if (has_written) begin
                    if (max_written_addr + 1'b1 < BUFR_SIZE) begin
                        write_en         <= 1'b1;
                        write_addr       <= max_written_addr + 1'b1;
                        ASCII_code_write <= 8'h04;
                        eot_addr         <= max_written_addr + 1'b1;
                        eot_valid        <= 1'b1;
                    end
                end else begin
                    // Empty buffer: place EOT at address 0
                    write_en         <= 1'b1;
                    write_addr       <= {BUFR_BIT_WIDTH{1'b0}};
                    ASCII_code_write <= 8'h04;
                    eot_addr         <= {BUFR_BIT_WIDTH{1'b0}};
                    eot_valid        <= 1'b1;
                end
            end else if (state == MENU && next_state == SOURCE) begin
                // Clear previous EOT marker before returning to the editor
                if (eot_valid) begin
                    write_en         <= 1'b1;
                    write_addr       <= eot_addr;
                    ASCII_code_write <= " ";
                    eot_valid        <= 1'b0;
                end
            end else if (next_state == ASM) begin
                asm_finished   <= 1'b0;
                lat_err_lex    <= 1'b0;
                lat_err_syntax <= 1'b0;
                lat_err_symbol <= 1'b0;
                lat_word_count <= 13'd0;
                asm_start      <= 1'b1;
            end else if (next_state == CPU) begin
                trace_count    <= 7'd0;
                cpu_start      <= 1'b1;
            end
        end else if (state == ASM && !asm_finished) begin
            if (asm_ram_we && asm_ram_addr < DUMP_DEPTH) begin
                dump_mem[asm_ram_addr[6:0]] <= asm_ram_wdata;
            end

            if (asm_done || asm_err_lex || asm_err_syntax || asm_err_symbol) begin
                lat_err_lex    <= asm_err_lex;
                lat_err_syntax <= asm_err_syntax;
                lat_err_symbol <= asm_err_symbol;
                lat_word_count <= asm_word_count;
                asm_finished   <= 1'b1;
            end
        end else if (state == CPU) begin
            if (cpu_trace_we && trace_count < TRACE_DEPTH) begin
                trace_mem[trace_count] <= cpu_trace_data;
                trace_count            <= trace_count + 7'd1;
            end
        end else if (state == SOURCE) begin
            if (key_is_valid && scancode != 8'h76) begin
                if (ASCII_char == 8'h08) begin
                    if (cursor_col > 0) begin
                        write_en         <= 1'b1;
                        cursor_col       <= cursor_col - 1;
                        write_addr       <= (cursor_row * CHARS_NUM) + (cursor_col - 1);
                        ASCII_code_write <= " ";
                    end else if (cursor_row > 0) begin
                        write_en         <= 1'b1;
                        cursor_row       <= cursor_row - 1;
                        cursor_col       <= CHARS_NUM - 1;
                        write_addr       <= ((cursor_row - 1) * CHARS_NUM) + (CHARS_NUM - 1);
                        ASCII_code_write <= " ";
                    end
                end else if (ASCII_char == 8'h0d) begin
                    if (cursor_row < LINES_NUM - 1) begin
                        cursor_col <= 0;
                        cursor_row <= cursor_row + 1;
                    end
                end else if (ASCII_char == 8'h09) begin
                    if (cursor_col < CHARS_NUM - 4) begin
                        cursor_col <= cursor_col + 4;
                    end else if (cursor_row < LINES_NUM - 1) begin
                        cursor_row <= cursor_row + 1;
                        cursor_col <= 0;
                    end
                end else if (ASCII_char == 8'h81) begin
                    if (cursor_col > 0) begin
                        cursor_col <= cursor_col - 1;
                    end else if (cursor_row > 0) begin
                        cursor_row <= cursor_row - 1;
                        cursor_col <= CHARS_NUM - 1;
                    end
                end else if (ASCII_char == 8'h8D) begin
                    if (cursor_row > 0)
                        cursor_row <= cursor_row - 1;
                end else if (ASCII_char == 8'h90) begin
                    if (cursor_row < LINES_NUM - 1)
                        cursor_row <= cursor_row + 1;
                end else if (ASCII_char == 8'h9D) begin
                    if (cursor_col < CHARS_NUM - 1) begin
                        cursor_col <= cursor_col + 1;
                    end else if (cursor_row < LINES_NUM - 1) begin
                        cursor_col <= 0;
                        cursor_row <= cursor_row + 1;
                    end
                end else begin
                    write_en         <= 1'b1;
                    ASCII_code_write <= ASCII_char;
                    write_addr       <= cur_addr;

                    if (!has_written || cur_addr > max_written_addr) begin
                        max_written_addr <= cur_addr;
                        has_written      <= 1'b1;
                    end

                    if (cursor_col < CHARS_NUM - 1) begin
                        cursor_col <= cursor_col + 1;
                    end else if (cursor_row < LINES_NUM - 1) begin
                        cursor_col <= 0;
                        cursor_row <= cursor_row + 1;
                    end
                end
            end
        end
    end

    // Viewport Sliding Window Logic
    always @(posedge clk25MHz) begin
        if (reset || next_state != state) begin
            viewport_scroll_top_row <= 0;
        end else if (cursor_row < viewport_scroll_top_row) begin
            viewport_scroll_top_row <= cursor_row;
        end else if (cursor_row > viewport_scroll_top_row + NUM_VIEWPORT_LINES) begin
            viewport_scroll_top_row <= cursor_row - NUM_VIEWPORT_LINES;
        end
    end

    assign display_state = state;
    assign glyph_pix_row = cursor_row - viewport_scroll_top_row;
    assign glyph_pix_col = cursor_col;

endmodule
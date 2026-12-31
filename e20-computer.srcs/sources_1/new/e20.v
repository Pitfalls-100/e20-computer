`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 11:30:41 PM
// Design Name: 
// Module Name: e20
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: The final top-level design module that integrates all of
//              the E20 computer's submodules in both the display and
//              compute datapaths (as well as memory file definitions)
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module e20 (
    input  wire       clk,       // 100 MHz Basys 3 onboard clock (W5)
    input  wire       btnC,      // Center push-button reset (U18)
    input  wire       PS2Clk,    // Pmod PS2 clock
    input  wire       PS2Data,   // Pmod PS2 data
    output wire [3:0] vgaRed,
    output wire [3:0] vgaGreen,
    output wire [3:0] vgaBlue,
    output wire       Hsync,
    output wire       Vsync
);

    // 100 MHz -> 25 MHz Clock Divider
    reg [1:0] clk_div = 2'd0;
    always @(posedge clk) clk_div <= clk_div + 2'd1;

    wire clk25MHz;
    BUFG u_bufg_25 (.I(clk_div[1]), .O(clk25MHz));

    // Synchronize pushbutton reset to clk25MHz
    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk25MHz) rst_sync <= {rst_sync[0], btnC};
    wire reset = rst_sync[1];

    // VGA & PS/2 interconnects
    wire [9:0]  pixel_x, pixel_y;
    wire        video_on, hsync, vsync;
    wire        rx_done_tick;
    wire [7:0]  rx_scancode;
    wire        key_is_valid;
    wire [7:0]  scancode_out, ASCII_char;

    // display_fsm <-> char_bufr / vga_renderer
    wire        write_en;
    wire [13:0] write_addr, vga_read_addr, asm_src_addr;
    wire [7:0]  ASCII_code_write, char_data;
    wire [2:0]  display_state;
    wire [6:0]  glyph_pix_col, glyph_pix_row, viewport_scroll_top_row;

    // Assembler interconnects
    wire        asm_start, asm_busy, asm_done;
    wire        asm_err_lex, asm_err_syntax, asm_err_symbol;
    wire [12:0] asm_word_count, lat_word_count;
    wire        lat_err_lex, lat_err_syntax, lat_err_symbol;
    wire        asm_ram_we;
    wire [12:0] asm_ram_addr;
    wire [15:0] asm_ram_wdata;

    // HEXDUMP & CPU trace read ports
    wire [6:0]   dump_rd_addr, trace_rd_addr, trace_count;
    wire [15:0]  dump_rd_data;
    wire [152:0] trace_rd_data;

    // CPU & RAM interconnects
    wire        cpu_start, cpu_running, cpu_halted;
    wire [12:0] instr_mem_addr, dmem_addr;
    wire [15:0] instr_mem_data, dmem_wdata, dmem_rdata;
    wire        dmem_we;
    wire        cpu_trace_we;
    wire [152:0] cpu_trace_data;

    // Shared memory port muxes
    wire [13:0] bufr_read_addr = asm_busy    ? asm_src_addr : vga_read_addr;
    wire        ram_we_a       = cpu_running ? 1'b0         : asm_ram_we;
    wire [12:0] ram_addr_a     = cpu_running ? instr_mem_addr    : asm_ram_addr;
    wire [15:0] ram_wdata_a    = asm_ram_wdata;

    // Submodule Instantiations
    vga_ctrl sync_and_sig_gen (
        .clk25MHz (clk25MHz),
        .reset    (reset),
        .pixel_x  (pixel_x),
        .pixel_y  (pixel_y),
        .video_on (video_on),
        .vsync    (vsync),
        .hsync    (hsync)
    );

    ps2_rx perixx_keyboard (
        .clk25MHz     (clk25MHz),
        .reset        (reset),
        .ps2_clk      (PS2Clk),
        .ps2_data     (PS2Data),
        .rx_done_tick (rx_done_tick),
        .scancode     (rx_scancode)
    );

    scan_to_ascii ps2_encoder (
        .clk25MHz     (clk25MHz),
        .reset        (reset),
        .rx_done_tick (rx_done_tick),
        .scancode_in  (rx_scancode),
        .key_is_valid (key_is_valid),
        .scancode_out (scancode_out),
        .ASCII_char   (ASCII_char)
    );

    display_fsm display_logic (
        .clk25MHz                (clk25MHz),
        .reset                   (reset),
        .scancode                (scancode_out),
        .ASCII_char              (ASCII_char),
        .key_is_valid            (key_is_valid),
        .write_en                (write_en),
        .write_addr              (write_addr),
        .ASCII_code_write        (ASCII_code_write),
        .display_state           (display_state),
        .glyph_pix_col           (glyph_pix_col),
        .glyph_pix_row           (glyph_pix_row),
        .viewport_scroll_top_row (viewport_scroll_top_row),
        .asm_ram_we              (asm_ram_we),
        .asm_ram_addr            (asm_ram_addr),
        .asm_ram_wdata           (asm_ram_wdata),
        .asm_busy                (asm_busy),
        .asm_done                (asm_done),
        .asm_err_lex             (asm_err_lex),
        .asm_err_syntax          (asm_err_syntax),
        .asm_err_symbol          (asm_err_symbol),
        .asm_word_count          (asm_word_count),
        .asm_start               (asm_start),
        .lat_err_lex             (lat_err_lex),
        .lat_err_syntax          (lat_err_syntax),
        .lat_err_symbol          (lat_err_symbol),
        .lat_word_count          (lat_word_count),
        .dump_rd_addr            (dump_rd_addr),
        .dump_rd_data            (dump_rd_data),
        .cpu_start               (cpu_start),
        .cpu_trace_we            (cpu_trace_we),
        .cpu_trace_data          (cpu_trace_data),
        .trace_rd_addr           (trace_rd_addr),
        .trace_rd_data           (trace_rd_data),
        .trace_count             (trace_count)
    );

    char_bufr internal_page_buffer (
        .clk              (clk25MHz),
        .write_en         (write_en),
        .write_addr       (write_addr),
        .ASCII_code_write (ASCII_code_write),
        .read_en          (1'b1),
        .read_addr        (bufr_read_addr),
        .ASCII_code_read  (char_data)
    );

    resident_asm #(
        .BUFR_SIZE   (9600),
        .BUFR_ADDR_W (14),
        .RAM_ADDR_W  (13),
        .MAX_SYMBLS  (32)
    )
    
    abs_asmblr (
        .clk25MHz   (clk25MHz),
        .reset      (reset),
        .start      (asm_start),
        .src_addr   (asm_src_addr),
        .src_char   (char_data),
        .ram_we     (asm_ram_we),
        .ram_addr   (asm_ram_addr),
        .ram_wdata  (asm_ram_wdata),
        .busy       (asm_busy),
        .done       (asm_done),
        .err_lex    (asm_err_lex),
        .err_syntax (asm_err_syntax),
        .err_symbol (asm_err_symbol),
        .word_count (asm_word_count)
    );

    e20_memfile #(.ADDR_W(13)) ram (
        .clk25MHz (clk25MHz),
        .we_a     (ram_we_a),
        .addr_a   (ram_addr_a),
        .wdata_a  (ram_wdata_a),
        .rdata_a  (instr_mem_data),
        .we_b     (dmem_we),
        .addr_b   (dmem_addr),
        .wdata_b  (dmem_wdata),
        .rdata_b  (dmem_rdata)
    );

    e20_cpu datapath_core (
        .clk25MHz        (clk25MHz),
        .reset           (reset),
        .start           (cpu_start),
        .running         (cpu_running),
        .halted          (cpu_halted),
        .instr_mem_addr  (instr_mem_addr),
        .instr_mem_data  (instr_mem_data),
        .dmem_we         (dmem_we),
        .dmem_addr       (dmem_addr),
        .dmem_wdata      (dmem_wdata),
        .dmem_rdata      (dmem_rdata),
        .trace_we        (cpu_trace_we),
        .trace_data      (cpu_trace_data)
    );

    vga_renderer acer_monitor (
        .clk25MHz                (clk25MHz),
        .reset                   (reset),
        .pixel_x                 (pixel_x),
        .pixel_y                 (pixel_y),
        .video_on                (video_on),
        .hsync                   (hsync),
        .vsync                   (vsync),
        .char_data               (char_data),
        .asm_busy                (asm_busy),
        .display_state           (display_state),
        .lat_err_lex             (lat_err_lex),
        .lat_err_syntax          (lat_err_syntax),
        .lat_err_symbol          (lat_err_symbol),
        .lat_word_count          (lat_word_count),
        .dump_rd_addr            (dump_rd_addr),
        .dump_rd_data            (dump_rd_data),
        .trace_rd_addr           (trace_rd_addr),
        .trace_rd_data           (trace_rd_data),
        .trace_count             (trace_count),
        .text_color_override     (12'h0F0),
        .use_color_override      (1'b0),
        .cursor_col              (glyph_pix_col),
        .cursor_row              (glyph_pix_row),
        .cursor_en               (display_state == 3'd3),
        .viewport_scroll_top_row (viewport_scroll_top_row),
        .char_addr               (vga_read_addr),
        .vga_red                 (vgaRed),
        .vga_green               (vgaGreen),
        .vga_blue                (vgaBlue),
        .hsync_out               (Hsync),
        .vsync_out               (Vsync)
    );

endmodule
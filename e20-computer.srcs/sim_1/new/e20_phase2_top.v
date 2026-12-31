`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls-100
// 
// Create Date: 12/30/2026
// Module Name: e20_phase2_top
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: Intermediate Phase 2 top-level integrating PS/2 keyboard input,
//              display state machine (with ASM + HEXDUMP frames), 120x80
//              sliding-window character buffer, 640x480 VGA text renderer,
//              and the on-chip resident E20 two-pass assembler.
//////////////////////////////////////////////////////////////////////////////////

module e20_phase2_top (
    input  wire       clk,       // 100 MHz Basys 3 onboard clock (W5)
    input  wire       btnC,      // Center pushbutton reset (U18)
    input  wire       PS2Clk,    // Pmod PS2 / USB-HID PS2 clock
    input  wire       PS2Data,   // Pmod PS2 / USB-HID PS2 data
    output wire [3:0] vgaRed,
    output wire [3:0] vgaGreen,
    output wire [3:0] vgaBlue,
    output wire       Hsync,
    output wire       Vsync
);

    // -------------------------------------------------------------------------
    // 100 MHz -> 25 MHz Clock Divider
    // -------------------------------------------------------------------------
    reg [1:0] clk_div = 2'd0;
    always @(posedge clk) begin
        clk_div <= clk_div + 2'd1;
    end
    
    wire clk25MHz;
    BUFG u_bufg_25 (
        .I (clk_div[1]),
        .O (clk25MHz)
    );

    // Synchronize pushbutton reset to clk25MHz
    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk25MHz) begin
        rst_sync <= {rst_sync[0], btnC};
    end
    wire reset = rst_sync[1];

    // -------------------------------------------------------------------------
    // Internal Pipeline Interconnects
    // -------------------------------------------------------------------------
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire       video_on;
    wire       hsync;
    wire       vsync;
    
    wire       rx_done_tick;
    wire [7:0] rx_scancode;

    wire       key_is_valid;
    wire [7:0] scancode_out;
    wire [7:0] ASCII_char;

    wire        write_en;
    wire [13:0] write_addr;
    wire [7:0]  ASCII_code_write;
    wire [2:0]  display_state;
    wire [6:0]  glyph_pix_col;
    wire [6:0]  glyph_pix_row;
    wire [6:0]  viewport_scroll_top_row;

    // char_bufr read port signals
    wire [13:0] vga_read_addr;
    wire [13:0] asm_src_addr;
    wire [7:0]  char_data;

    // -------------------------------------------------------------------------
    // Resident Assembler Interconnects
    // -------------------------------------------------------------------------
    wire        asm_start;
    wire        asm_busy;
    wire        asm_done;
    wire        asm_err_lex;
    wire        asm_err_syntax;
    wire        asm_err_symbol;
    wire [12:0] asm_word_count;

    // Latched assembler status signals from display_fsm -> vga_renderer
    wire        lat_err_lex;
    wire        lat_err_syntax;
    wire        lat_err_symbol;
    wire [12:0] lat_word_count;

    // HEXDUMP read port between vga_renderer -> display_fsm's dump_mem
    wire [6:0]  dump_rd_addr;
    wire [15:0] dump_rd_data;

    // Assembler machine-code write port (fed into display_fsm HEXDUMP capture;
    // will also feed e20_ram Port A once the E20 CPU datapath is integrated)
    wire        ram_we;
    wire [12:0] ram_addr;
    wire [15:0] ram_wdata;

    // Mux char_bufr read port: assembler owns it while busy, VGA owns it otherwise
    wire [13:0] bufr_read_addr = asm_busy ? asm_src_addr : vga_read_addr;

    // Color override signals (vga_renderer already handles BOOTUP & ASM internally,
    // so these default to off unless you want to override another state later)
    wire        use_color_override  = 1'b0;
    wire [11:0] text_color_override = 12'h0F0;

    // -------------------------------------------------------------------------
    // Submodule Instantiations
    // -------------------------------------------------------------------------
    vga_ctrl sync_and_signal_gen (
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
        // Assembler handshake & status
        .asm_start               (asm_start),
        .asm_busy                (asm_busy),
        .asm_done                (asm_done),
        .asm_err_lex             (asm_err_lex),
        .asm_err_syntax          (asm_err_syntax),
        .asm_err_symbol          (asm_err_symbol),
        .asm_word_count          (asm_word_count),
        // Latched status outputs for vga_renderer
        .lat_err_lex             (lat_err_lex),
        .lat_err_syntax          (lat_err_syntax),
        .lat_err_symbol          (lat_err_symbol),
        .lat_word_count          (lat_word_count),
        // HEXDUMP read port for vga_renderer
        .dump_rd_addr            (dump_rd_addr),
        .dump_rd_data            (dump_rd_data),
        // Assembler write port capture for HEXDUMP frame
        .asm_ram_we              (ram_we),
        .asm_ram_addr            (ram_addr),
        .asm_ram_wdata           (ram_wdata)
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
    ) e20_assembler (
        .clk25MHz   (clk25MHz),
        .reset      (reset),
        .start      (asm_start),
        .src_addr   (asm_src_addr),
        .src_char   (char_data),
        .ram_we     (ram_we),
        .ram_addr   (ram_addr),
        .ram_wdata  (ram_wdata),
        .busy       (asm_busy),
        .done       (asm_done),
        .err_lex    (asm_err_lex),
        .err_syntax (asm_err_syntax),
        .err_symbol (asm_err_symbol),
        .word_count (asm_word_count)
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
        .text_color_override     (text_color_override),
        .use_color_override      (use_color_override),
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
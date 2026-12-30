`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls-100
// 
// Create Date: 12/03/2026
// Module Name: e20_top
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: Top-level hardware wrapper integrating PS/2 keyboard input,
//              display state machine, 120x80 sliding-window character buffer,
//              and 640x480 VGA text renderer on the Basys 3.
//////////////////////////////////////////////////////////////////////////////////

module e20_phase1_demo (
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

    wire [13:0] read_addr;
    wire [7:0]  char_data;

    // -------------------------------------------------------------------------
    // Submodule Instantiations
    // -------------------------------------------------------------------------
    vga_ctrl sync_and_signal_gen (
        .clk25MHz (clk25MHz),
        .reset     (reset),
        .pixel_x   (pixel_x),
        .pixel_y   (pixel_y),
        .video_on  (video_on),
        .vsync     (vsync),
        .hsync     (hsync)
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
        .viewport_scroll_top_row (viewport_scroll_top_row)
    );

    char_bufr internal_page_buffer (
        .clk              (clk25MHz),
        .write_en         (write_en),
        .write_addr       (write_addr),
        .ASCII_code_write (ASCII_code_write),
        .read_en          (1'b1),
        .read_addr        (read_addr),
        .ASCII_code_read  (char_data)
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
        .cursor_col              (glyph_pix_col),
        .cursor_row              (glyph_pix_row),
        .cursor_en               (display_state == 3'd2), // SOURCE state only
        .viewport_scroll_top_row (viewport_scroll_top_row),
        .char_addr               (read_addr),
        .vga_red                 (vgaRed),
        .vga_green               (vgaGreen),
        .vga_blue                (vgaBlue),
        .hsync_out               (Hsync),
        .vsync_out               (Vsync)
    );

endmodule
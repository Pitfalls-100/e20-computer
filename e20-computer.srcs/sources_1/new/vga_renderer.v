`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls-100
// 
// Create Date: 11/15/2026 02:48:45 PM
// Design Name: 
// Module Name: vga_renderer
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A VGA text render that relies on the VGA synchronization and ROM
//              submodules to display text in the viewport of an ACER Monitor
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments: This top-level module will be replaced as the top-level
//                      module as the design grows through its iterative versions
// 
//////////////////////////////////////////////////////////////////////////////////


module vga_renderer(
    // Needed by submodules
    input clk25MHz,
    input reset,
    // Needed by sync_gen (the VGA controller)
    input [9:0] pixel_x, pixel_y,
    input video_on, hsync, vsync,
    // Provided by viewport (the character buffer) 
    input [7:0] char_data,
    // Display state & Phase 2 color override inputs
    input [2:0]  display_state,
    input [11:0] text_color_override,
    input        use_color_override,
    // Cursor inputs
    input [6:0] cursor_col,
    input [6:0] cursor_row,
    input cursor_en,
    input [6:0] viewport_scroll_top_row,
    // Sent to the viewport
    output [13:0] char_addr,
    // Produced by sync_gen and used to display the viewport
    output [3:0] vga_red, vga_green, vga_blue,
    // Delay adjusted synchronizations
    output hsync_out, vsync_out
    );

    localparam BOOTUP = 3'd0;

    wire [6:0] col = pixel_x[9:3];
    wire [2:0] glyph_x = pixel_x[2:0];
    wire [6:0] row = pixel_y[9:3];
    wire [2:0] glyph_y = pixel_y[2:0];
    
    wire [6:0] bufr_row = row + viewport_scroll_top_row;
    assign char_addr = (bufr_row << 6) + (bufr_row << 4) + col;
    
    // Setting up sync_gen delay to account for BRAM timing
    reg [1:0] delay_video, delay_hsync, delay_vsync; 
    
    always @(posedge clk25MHz) begin
        if (reset) begin
            delay_video <= 2'b00;
            delay_hsync <= 2'b11;
            delay_vsync <= 2'b11;
        end
        else begin
            delay_video <= { delay_video[0], video_on };
            delay_hsync <= { delay_hsync[0], hsync };
            delay_vsync <= { delay_vsync[0], vsync };
        end
    end
    
    // Setting up text processing delay pipeline
    reg [2:0] glyph_x_delay_1, glyph_x_delay_2;
    reg [2:0] glyph_y_delay;
    reg [6:0] row_delay_1, row_delay_2;
    reg [6:0] col_delay_1, col_delay_2;
    reg       is_custom_tile_delay;
    
    always @(posedge clk25MHz) begin
        if (reset) begin
            glyph_x_delay_1      <= 0;
            glyph_y_delay        <= 0;
            row_delay_1          <= 0;
            col_delay_1          <= 0;
            glyph_x_delay_2      <= 0;
            row_delay_2          <= 0;
            col_delay_2          <= 0;
            is_custom_tile_delay <= 1'b0;
        end
        else begin
            glyph_x_delay_1      <= glyph_x;
            glyph_x_delay_2      <= glyph_x_delay_1;
            glyph_y_delay        <= glyph_y;
            row_delay_1          <= row;
            row_delay_2          <= row_delay_1;
            col_delay_1          <= col;
            col_delay_2          <= col_delay_1;
            // char_data arrives 1 cycle after char_addr; delay 1 more cycle to match font_rom output
            is_custom_tile_delay <= char_data[7];
        end
    end
    
    wire [7:0] row_data;
    font_rom ROM (
        .clk       (clk25MHz),
        .asciiCode (char_data),
        .charRow   (glyph_y_delay),
        .rowData   (row_data)
    );
    
    wire glyph_bit    = row_data[~glyph_x_delay_2];
    wire cursor_match = cursor_en && (col_delay_2 == cursor_col) && (row_delay_2 == cursor_row);
    wire pixel_on     = glyph_bit ^ cursor_match;

    // Foreground color selection:
    // - During BOOTUP: custom logo tiles (0x80..0xCD) render in white (12'hFFF),
    //   while standard ASCII text ("An", "Computer System") renders in neon green (12'h0F0).
    // - During Phase 2 ASM frame: assert use_color_override with 12'hFFF ("Done!") or 12'hF00 ("Error!").
    // - All other text defaults to neon green (12'h0F0).
    reg [11:0] active_fg_color;
    always @(*) begin
        if (display_state == BOOTUP && is_custom_tile_delay)
            active_fg_color = 12'hFFF;
        else if (use_color_override)
            active_fg_color = text_color_override;
        else
            active_fg_color = 12'h0F0;
    end
       
    assign { vga_red, vga_green, vga_blue } = (delay_video[1] && pixel_on) ? active_fg_color : 12'h000;
    assign hsync_out = delay_hsync[1];
    assign vsync_out = delay_vsync[1];
    
endmodule
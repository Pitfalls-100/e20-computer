`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls-100
// 
// Create Date: 12/03/2026 11:01:37 PM
// Design Name: 
// Module Name: phase1a_test
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A slightly more robust test of the VGA display subsystem that also
//              tests the PS/2 keyboard subsystem in tandem, it connects both of
//              these systems to simulate the datapath of a user's input and the
//              .ppm files show the compartmentalization of the viewport and the
//              internal character buffer (which will be important moving into
//              phase 2)
// 
// Dependencies: ps2_rx.v, scan_to_ascii.v, display_fsm.v, vga_render.v, font_rom.v 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////
module phase1a_test;

    // 25 MHz clock & control
    reg clk25MHz = 1'b0;
    reg reset    = 1'b1;

    // Physical PS/2 lines (idle high)
    reg ps2_clk  = 1'b1;
    reg ps2_data = 1'b1;

    always #20 clk25MHz = ~clk25MHz; // 40 ns period = 25 MHz

    // -------------------------------------------------------------------------
    // Standard 640x480 @ 60 Hz VGA Sync Generator (800x525 total @ 25 MHz)
    // -------------------------------------------------------------------------
    reg [9:0] h_cnt = 10'd0;
    reg [9:0] v_cnt = 10'd0;

    always @(posedge clk25MHz) begin
        if (reset) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else if (h_cnt == 10'd799) begin
            h_cnt <= 10'd0;
            v_cnt <= (v_cnt == 10'd524) ? 10'd0 : (v_cnt + 10'd1);
        end else begin
            h_cnt <= h_cnt + 10'd1;
        end
    end

    wire [9:0] pixel_x  = h_cnt;
    wire [9:0] pixel_y  = v_cnt;
    wire       video_on = (h_cnt < 10'd640) && (v_cnt < 10'd480);
    wire       hsync    = ~((h_cnt >= 10'd656) && (h_cnt < 10'd752));
    wire       vsync    = ~((v_cnt >= 10'd490) && (v_cnt < 10'd492));

    // -------------------------------------------------------------------------
    // Pipeline Interconnects
    // -------------------------------------------------------------------------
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

    wire [3:0] vga_red, vga_green, vga_blue;
    wire       hsync_out, vsync_out;

    // -------------------------------------------------------------------------
    // DUT Instantiations
    // -------------------------------------------------------------------------
    ps2_rx u_ps2_rx (
        .clk25MHz     (clk25MHz),
        .reset        (reset),
        .ps2_clk      (ps2_clk),
        .ps2_data     (ps2_data),
        .rx_done_tick (rx_done_tick),
        .scancode     (rx_scancode)
    );

    scan_to_ascii u_scan_to_ascii (
        .clk25MHz     (clk25MHz),
        .reset        (reset),
        .rx_done_tick (rx_done_tick),
        .scancode_in  (rx_scancode),
        .key_is_valid (key_is_valid),
        .scancode_out (scancode_out),
        .ASCII_char   (ASCII_char)
    );

    display_fsm u_display_fsm (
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

    char_bufr u_char_bufr (
        .clk              (clk25MHz),
        .write_en         (write_en),
        .write_addr       (write_addr),
        .ASCII_code_write (ASCII_code_write),
        .read_en          (1'b1),
        .read_addr        (read_addr),
        .ASCII_code_read  (char_data)
    );

    vga_renderer u_vga_renderer (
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
        .cursor_en               (display_state == 3'd2), // Active in SOURCE only
        .viewport_scroll_top_row (viewport_scroll_top_row),
        .char_addr               (read_addr),
        .vga_red                 (vga_red),
        .vga_green               (vga_green),
        .vga_blue                (vga_blue),
        .hsync_out               (hsync_out),
        .vsync_out               (vsync_out)
    );

    // -------------------------------------------------------------------------
    // PS/2 Stimulus Tasks (~12.5 kHz PS/2 Clock)
    // -------------------------------------------------------------------------
    task send_ps2_byte(input [7:0] data);
        reg [10:0] frame;
        integer i;
        begin
            // {stop(1), odd_parity, data[7:0], start(0)}
            frame = {1'b1, ~(^data), data, 1'b0};
            for (i = 0; i < 11; i = i + 1) begin
                ps2_data = frame[i];
                #40_000;
                ps2_clk  = 1'b0;
                #40_000;
                ps2_clk  = 1'b1;
            end
            ps2_data = 1'b1;
            #80_000; // Inter-byte idle gap
        end
    endtask

    task press_key(input [7:0] code);
        begin
            send_ps2_byte(code);
            send_ps2_byte(8'hF0);
            send_ps2_byte(code);
        end
    endtask

    task press_ext_key(input [7:0] code);
        begin
            send_ps2_byte(8'hE0);
            send_ps2_byte(code);
            send_ps2_byte(8'hE0);
            send_ps2_byte(8'hF0);
            send_ps2_byte(code);
        end
    endtask

    // -------------------------------------------------------------------------
    // VGA Frame Capture Task (.ppm P3 ASCII format, 640x480, 4-bit color 0..15)
    // -------------------------------------------------------------------------
    task capture_ppm_frame(input [255:0] filename);
        integer fd;
        integer px_count;
        begin
            fd = $fopen(filename, "w");
            if (fd == 0) begin
                $display("ERROR: Could not open %0s", filename);
                $finish;
            end

            $fwrite(fd, "P3\n640 480\n15\n");

            // Sync to start of next frame
            @(negedge vsync_out);
            @(posedge vsync_out);

            px_count = 0;
            while (px_count < (640 * 480)) begin
                @(posedge clk25MHz);
                if (u_vga_renderer.delay_video[1]) begin
                    $fwrite(fd, "%0d %0d %0d\n", vga_red, vga_green, vga_blue);
                    px_count = px_count + 1;
                end
            end

            $fclose(fd);
            $display("[%0t ns] Saved VGA frame: %0s", $time, filename);
        end
    endtask

    // -------------------------------------------------------------------------
    // Main Verification Stimulus
    // -------------------------------------------------------------------------
    integer line_idx;

    initial begin
        // 1. Reset & wait for START screen static_frame sweep (9,601 cycles)
        repeat (5) @(posedge clk25MHz);
        reset = 1'b0;
        repeat (9620) @(posedge clk25MHz);

        // Capture START screen
        capture_ppm_frame("e20_start_frame.ppm");

        // 2. START -> MENU (Enter = 8'h5A) -> SOURCE ('1' = 8'h16)
        press_key(8'h5A);
        repeat (9620) @(posedge clk25MHz);
        
        capture_ppm_frame("e20_menu_frame.ppm");
        
        press_key(8'h16);
        repeat (9620) @(posedge clk25MHz);

        // 3. Type "ADD R1, R2" on Row 0 (testing Shift and Backspace)
        press_key(8'h1C); // 'a'
        press_key(8'h23); // 'd'
        press_key(8'h23); // 'd'
        press_key(8'h29); // Space
        send_ps2_byte(8'h12); // Left Shift make
        press_key(8'h25); // '$'
        send_ps2_byte(8'hF0); send_ps2_byte(8'h12); // Left Shift break
        press_key(8'h16); // '1'
        press_key(8'h41); // ','
        press_key(8'h29); // Space
        send_ps2_byte(8'h12); // Left Shift make
        press_key(8'h25); // '$'
        send_ps2_byte(8'hF0); send_ps2_byte(8'h12); // Left Shift break
        press_key(8'h26); // '3' (typo)
        press_key(8'h66); // Backspace
        press_key(8'h1E); // '2'
        press_key(8'h41); // ','
        press_key(8'h29); // Space
        send_ps2_byte(8'h12); // Left Shift make
        press_key(8'h25); // '$'
        send_ps2_byte(8'hF0); send_ps2_byte(8'h12); // Left Shift break
        press_key(8'h26); // '3'
        

        // 4. Press Enter 62 times to scroll viewport past row 59 (scroll_top_row = 3)
        for (line_idx = 0; line_idx < 62; line_idx = line_idx + 1) begin
            press_key(8'h5A); // Enter
        end
        
        // 5. On rows 62 and 62 type
        // done:
        //      halt
        press_key(8'h23); // 'd'
        press_key(8'h44); // 'o'
        press_key(8'h31); // 'n'
        press_key(8'h24); // 'e'
        send_ps2_byte(8'h12); // Left Shift make
        press_key(8'h4C); // :
        send_ps2_byte(8'hF0); send_ps2_byte(8'h12); // Left Shift break
        press_key(8'h5A); // Enter
        press_key(8'h0D); // Tab
        press_key(8'h33); // 'h'
        press_key(8'h1C); // 'a'
        press_key(8'h4B); // 'l'
        press_key(8'h2C); // 't'

        // Capture scrolled-down view (Row 0 off-screen, end of program text,
        // and cursor at bottom)
        capture_ppm_frame("source_frame_scrolled_down_view.ppm");

        // 6. Press Up Arrow (8'hE0, 8'h75) 62 times to scroll back to Row 0
        for (line_idx = 0; line_idx < 63; line_idx = line_idx + 1) begin
            press_ext_key(8'h75);
        end

        // Capture scrolled-up view ("    add $1, $2, $3" restored at Row 0!)
        capture_ppm_frame("source_frame_scrolled_up_view.ppm");

        $display("All Phase 1a verification frames captured successfully.");
        $finish;
    end

endmodule

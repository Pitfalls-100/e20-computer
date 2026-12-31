`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 11:23:15 PM
// Design Name: 
// Module Name: complete_e20_test
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: The final test for the E20 computer project; this test
//              integrates every subsystem of the computer from phase 1
//              and phase 2 of the project after this the final bitstream
//              will be generated and the project will be complete*
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments: *Though the description notes that this the the
//                      final test for this project/computer, I may or
//                      not in the future consider adding more components
//                      and consequently, more tests to it (but probably
//                      not unless I'm given a pretty good reason to...)
// 
//////////////////////////////////////////////////////////////////////////////////


module complete_e20_test;

    reg        clk;      // 100 MHz Basys3 clock
    reg        btnC;     // Center pushbutton reset
    reg        PS2Clk;
    reg        PS2Data;

    wire [3:0] vgaRed;
    wire [3:0] vgaGreen;
    wire [3:0] vgaBlue;
    wire       Hsync;
    wire       Vsync;

    // Instantiate complete E20 top-level
    e20 dut (
        .clk      (clk),
        .btnC     (btnC),
        .PS2Clk   (PS2Clk),
        .PS2Data  (PS2Data),
        .vgaRed   (vgaRed),
        .vgaGreen (vgaGreen),
        .vgaBlue  (vgaBlue),
        .Hsync    (Hsync),
        .Vsync    (Vsync)
    );

    // 100 MHz clock (10 ns period)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // PS/2 Scan-Code Transmitter Task
    task send_ps2_byte;
        input [7:0] data;
        integer b;
        reg parity;
        begin
            parity = ~(^data);
            PS2Data = 1'b0;
            #2000; PS2Clk = 1'b0; #2000; PS2Clk = 1'b1;
            for (b = 0; b < 8; b = b + 1) begin
                PS2Data = data[b];
                #2000; PS2Clk = 1'b0; #2000; PS2Clk = 1'b1;
            end
            PS2Data = parity;
            #2000; PS2Clk = 1'b0; #2000; PS2Clk = 1'b1;
            PS2Data = 1'b1;
            #2000; PS2Clk = 1'b0; #2000; PS2Clk = 1'b1;
            #4000;
        end
    endtask

    task press_key;
        input [7:0] make_code;
        begin
            send_ps2_byte(make_code);
            send_ps2_byte(8'hF0);
            send_ps2_byte(make_code);
            #20000;
        end
    endtask

    // Helper to preload E20 assembly program into char_bufr
    integer row_idx;
    integer col_idx;
    integer wp;
    task write_line;
        input [8*64-1:0] line;
        integer idx;
        reg [7:0] ch;
        reg started;
        begin
            started = 1'b0;
            col_idx = 0;
            for (idx = 63; idx >= 0; idx = idx - 1) begin
                ch = line[idx*8 +: 8];
                if (ch != 8'h00)
                    started = 1'b1;
                if (started && ch != 8'h00 && col_idx < 79) begin
                    dut.internal_page_buffer.ram[row_idx * 80 + col_idx] = ch;
                    col_idx = col_idx + 1;
                end
            end
            dut.internal_page_buffer.ram[row_idx * 80 + col_idx] = 8'h0A;
            wp = row_idx * 80 + col_idx + 1;
            row_idx = row_idx + 1;
        end
    endtask

    task preload_debug_program;
        integer clr_i;
        begin
            for (clr_i = 0; clr_i < 9600; clr_i = clr_i + 1)
                dut.internal_page_buffer.ram[clr_i] = 8'h20;

            row_idx = 0;
            wp      = 0;
            write_line("# E20 Assembler Test Program");
            write_line("main:");
            write_line("    movi $1, 5");
            write_line("    addi $2, $1, -2");
            write_line("    slti $3, $2, 10");
            write_line("    add  $4, $1, $2");
            write_line("    sub  $5, $1, $2");
            write_line("    or   $6, $1, $2");
            write_line("    and  $7, $1, $2");
            write_line("    slt  $6, $2, $1");
            write_line("    sw   $4, 0($0)");
            write_line("    lw   $5, 0($0)");
            write_line("    jeq  $4, $5, equal");
            write_line("    nop");
            write_line("equal:");
            write_line("    jal  func");
            write_line("    j    done");
            write_line("func:");
            write_line("    addi $1, $1, 1");
            write_line("    jr   $7");
            write_line("done:");
            write_line("    halt");
            write_line("data_pos:");
            write_line("    .fill 42");
            write_line("data_neg:");
            write_line("    .fill -1");
            write_line("data_lbl:");
            write_line("    .fill func");
            dut.internal_page_buffer.ram[row_idx * 80] = 8'h04; // EOT
            $display("[%0t] Preloaded %0d lines (%0d bytes) into char_bufr", $time, row_idx, wp);
        end
    endtask

    task wait_frame_draw;
        begin
            repeat (10000) @(posedge dut.clk25MHz);
        end
    endtask

    task capture_ppm;
        input [8*32-1:0] filename;
        integer fd;
        integer x, y;
        begin
            fd = $fopen(filename, "w");
            if (fd == 0) begin
                $display("ERROR: Could not open %0s for writing.", filename);
            end else begin
                $fwrite(fd, "P3\n640 480\n255\n");
                @(negedge Vsync);
                for (y = 0; y < 480; y = y + 1) begin
                    for (x = 0; x < 640; x = x + 1) begin
                        @(posedge dut.clk25MHz);
                        while (!dut.video_on) @(posedge dut.clk25MHz);
                        $fwrite(fd, "%0d %0d %0d ",
                                vgaRed * 17, vgaGreen * 17, vgaBlue * 17);
                    end
                    $fwrite(fd, "\n");
                end
                $fclose(fd);
                $display("[%0t] Saved %0s", $time, filename);
            end
        end
    endtask

    initial begin
        PS2Clk  = 1'b1;
        PS2Data = 1'b1;
        btnC    = 1'b1;

        repeat (20) @(posedge clk);
        btnC = 1'b0;

        // 1. BOOTUP frame
        wait_frame_draw;
        capture_ppm("frame_bootup.ppm");

        // 2. BOOTUP -> START (Enter)
        $display("[%0t] Pressing Enter (BOOTUP -> START)", $time);
        press_key(8'h5A);
        wait_frame_draw;
        capture_ppm("frame_start.ppm");

        // 3. START -> MENU (Enter)
        $display("[%0t] Pressing Enter (START -> MENU)", $time);
        press_key(8'h5A);
        wait_frame_draw;
        capture_ppm("frame_menu.ppm");

        // 4. MENU -> SOURCE ('1')
        $display("[%0t] Pressing '1' (MENU -> SOURCE)", $time);
        press_key(8'h16);
        wait_frame_draw;

        // 5. Preload test program & capture SOURCE
        preload_debug_program;
        capture_ppm("frame_source.ppm");

        // 6. SOURCE -> MENU (Esc)
        $display("[%0t] Pressing Esc (SOURCE -> MENU)", $time);
        press_key(8'h76);
        wait_frame_draw;

        // Re-preload before ASM
        preload_debug_program;

        // 7. MENU -> ASM ('2')
        $display("[%0t] Pressing '2' (MENU -> ASM)", $time);
        press_key(8'h1E);

        // 8. Wait for resident_asm to finish
        wait (dut.asm_done || dut.asm_err_lex || dut.asm_err_syntax || dut.asm_err_symbol);
        $display("[%0t] ASM finished: done=%b err_lex=%b err_syn=%b err_sym=%b word_count=%0d",
                 $time, dut.asm_done, dut.asm_err_lex, dut.asm_err_syntax, dut.asm_err_symbol, dut.asm_word_count);

        wait_frame_draw;
        capture_ppm("frame_asm_status.ppm");

        // 9. ASM -> HEXDUMP (Enter)
        $display("[%0t] Pressing Enter (ASM -> HEXDUMP)", $time);
        press_key(8'h5A);
        wait_frame_draw;
        capture_ppm("frame_hexdump.ppm");

        // 10. HEXDUMP -> MENU (Esc)
        $display("[%0t] Pressing Esc (HEXDUMP -> MENU)", $time);
        press_key(8'h76);
        wait_frame_draw;

        // 11. MENU -> CPU ('3')
        $display("[%0t] Pressing '3' (MENU -> CPU)", $time);
        press_key(8'h26);

        // 12. Wait for CPU to halt
        wait (dut.cpu_halted);
        $display("[%0t] CPU halted! trace_count=%0d", $time, dut.trace_count);
        $display("Final GPRs: $1=%h $2=%h $3=%h $4=%h $5=%h $6=%h $7=%h",
                 dut.datapath_core.gprs.regs[1],
                 dut.datapath_core.gprs.regs[2],
                 dut.datapath_core.gprs.regs[3],
                 dut.datapath_core.gprs.regs[4],
                 dut.datapath_core.gprs.regs[5],
                 dut.datapath_core.gprs.regs[6],
                 dut.datapath_core.gprs.regs[7]);

        wait_frame_draw;
        capture_ppm("frame_cpu.ppm");

        $display("=== Complete E20 System Test Finished ===");
        $stop;
    end

endmodule
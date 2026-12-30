`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 05:40:57 PM
// Design Name: 
// Module Name: e20_asm_test
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module e20_asm_test;
    localparam BUFR_SIZE   = 9600;
    localparam BUFR_ADDR_W = 14;
    localparam RAM_ADDR_W  = 13;

    reg                    clk25MHz;
    reg                    reset;
    reg                    start;

    wire [BUFR_ADDR_W-1:0] src_addr;
    reg  [7:0]             src_char;

    wire                   ram_we;
    wire [RAM_ADDR_W-1:0]  ram_addr;
    wire [15:0]            ram_wdata;

    wire                   busy;
    wire                   done;
    wire                   err_lex;
    wire                   err_syntax;
    wire                   err_symbol;
    wire [RAM_ADDR_W-1:0]  word_count;

    // Simulated source character buffer BRAM & E20 RAM
    reg [7:0]  char_bufr [0:BUFR_SIZE-1];
    reg [15:0] e20_ram   [0:31];
    reg [15:0] expected  [0:19];

    integer i, pass_cnt, fail_cnt;

    // Instantiate DUT
    resident_asm #(
        .BUFR_SIZE   (BUFR_SIZE),
        .BUFR_ADDR_W (BUFR_ADDR_W),
        .RAM_ADDR_W  (RAM_ADDR_W),
        .MAX_SYMBLS  (32)
    ) dut (
        .clk25MHz   (clk25MHz),
        .reset      (reset),
        .start      (start),
        .src_addr   (src_addr),
        .src_char   (src_char),
        .ram_we     (ram_we),
        .ram_addr   (ram_addr),
        .ram_wdata  (ram_wdata),
        .busy       (busy),
        .done       (done),
        .err_lex    (err_lex),
        .err_syntax (err_syntax),
        .err_symbol (err_symbol),
        .word_count (word_count)
    );

    // 25 MHz clock (40 ns period)
    initial clk25MHz = 1'b0;
    always #20 clk25MHz = ~clk25MHz;

    // Synchronous 1-cycle BRAM read model (matches Basys3 BRAM)
    always @(posedge clk25MHz) begin
        if (src_addr < BUFR_SIZE)
            src_char <= char_bufr[src_addr];
        else
            src_char <= 8'h04; // EOT
    end

    // Capture writes to E20 RAM
    always @(posedge clk25MHz) begin
        if (ram_we && ram_addr < 32)
            e20_ram[ram_addr] <= ram_wdata;
    end

    // Helper task to append a line + '\n' into char_bufr
    integer wp;
    task write_line;
        input [8*64-1:0] line;
        integer idx;
        reg [7:0] ch;
        reg started;
        begin
            started = 1'b0;
            for (idx = 63; idx >= 0; idx = idx - 1) begin
                ch = line[idx*8 +: 8];
                if (ch != 8'h00)
                    started = 1'b1;
                if (started && ch != 8'h00) begin
                    char_bufr[wp] = ch;
                    wp = wp + 1;
                end
            end
            char_bufr[wp] = 8'h0A; // '\n'
            wp = wp + 1;
        end
    endtask

    initial begin
        // Clear buffers
        for (i = 0; i < BUFR_SIZE; i = i + 1)
            char_bufr[i] = 8'h00;
        for (i = 0; i < 32; i = i + 1)
            e20_ram[i] = 16'hXXXX;

        // Expected machine code from E20 test program
        expected[0]  = 16'b0010000010000101; // main: movi $1,5
        expected[1]  = 16'b0010010101111110; // addi $2,$1,-2
        expected[2]  = 16'b1110100110001010; // slti $3,$2,10
        expected[3]  = 16'b0000010101000000; // add $4,$1,$2
        expected[4]  = 16'b0000010101010001; // sub $5,$1,$2
        expected[5]  = 16'b0000010101100010; // or $6,$1,$2
        expected[6]  = 16'b0000010101110011; // and $7,$1,$2
        expected[7]  = 16'b0000100011100100; // slt $6,$2,$1
        expected[8]  = 16'b1010001000000000; // sw $4,0($0)
        expected[9]  = 16'b1000001010000000; // lw $5,0($0)
        expected[10] = 16'b1101001010000001; // jeq $4,$5,equal
        expected[11] = 16'b0000000000000000; // nop
        expected[12] = 16'b0110000000001110; // equal: jal func
        expected[13] = 16'b0100000000010000; // j done
        expected[14] = 16'b0010010010000001; // func: addi $1,$1,1
        expected[15] = 16'b0001110000001000; // jr $7
        expected[16] = 16'b0100000000010000; // done: halt
        expected[17] = 16'b0000000000101010; // data_pos: .fill 42
        expected[18] = 16'b1111111111111111; // data_neg: .fill -1
        expected[19] = 16'b0000000000001110; // data_lbl: .fill func

        // Load E20 test program into char_bufr
        wp = 0;
        write_line("# E20 Assembler Test Program");
        write_line("main:");
        write_line("    movi $1, 5           # pseudo: addi $1, $0, 5");
        write_line("    addi $2, $1, -2      # negative immediate");
        write_line("    slti $3, $2, 10      # $3 = 1");
        write_line("    add  $4, $1, $2      # func 0000");
        write_line("    sub  $5, $1, $2      # func 0001");
        write_line("    or   $6, $1, $2      # func 0010");
        write_line("    and  $7, $1, $2      # func 0011");
        write_line("    slt  $6, $2, $1      # func 0100");
        write_line("    sw   $4, 0($0)       # store $4");
        write_line("    lw   $5, 0($0)       # load into $5");
        write_line("    jeq  $4, $5, equal   # offset = 1");
        write_line("    nop                  # skipped");
        write_line("equal:");
        write_line("    jal  func            # jump to func (14)");
        write_line("    j    done            # jump to done (16)");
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
        char_bufr[wp] = 8'h04; // EOT

        // Reset & start
        reset = 1'b1;
        start = 1'b0;
        repeat (5) @(posedge clk25MHz);
        reset = 1'b0;
        repeat (2) @(posedge clk25MHz);

        start = 1'b1;
        @(posedge clk25MHz);
        start = 1'b0;

        // Wait for completion or error (with timeout)
        fork : wait_blk
            begin
                wait (done || err_lex || err_syntax || err_symbol);
                disable wait_blk;
            end
            begin
                repeat (50000) @(posedge clk25MHz);
                $display("TIMEOUT: assembler did not finish.");
                disable wait_blk;
            end
        join

        repeat (2) @(posedge clk25MHz);
        $display("=== Assembler Finished ===");
        $display("done=%b err_lex=%b err_syntax=%b err_symbol=%b word_count=%0d",
                 done, err_lex, err_syntax, err_symbol, word_count);

        pass_cnt = 0;
        fail_cnt = 0;
        for (i = 0; i < 20; i = i + 1) begin
            if (e20_ram[i] === expected[i]) begin
                $display("PASS ram[%0d] = 16'b%016b", i, e20_ram[i]);
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("FAIL ram[%0d] = 16'b%016b (expected 16'b%016b)",
                         i, e20_ram[i], expected[i]);
                fail_cnt = fail_cnt + 1;
            end
        end
        $display("Summary: %0d passed, %0d failed", pass_cnt, fail_cnt);
        $stop;
    end
endmodule
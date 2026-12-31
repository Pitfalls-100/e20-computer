`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 10:57:02 PM
// Design Name: 
// Module Name: e20_memfile
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A simple true dual port ram that interfaces with the
//              resident assembler and E20 cpu
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module e20_memfile #(
    parameter ADDR_W = 13,              // 8192 words (matches E20 13-bit address space)
    parameter DEPTH  = (1 << ADDR_W)
)(
    input  wire              clk25MHz,

    // Port A: Instruction / Assembler Write Port
    input  wire              we_a,
    input  wire [ADDR_W-1:0] addr_a,
    input  wire [15:0]       wdata_a,
    output reg  [15:0]       rdata_a,

    // Port B: Data Memory Port (lw / sw)
    input  wire              we_b,
    input  wire [ADDR_W-1:0] addr_b,
    input  wire [15:0]       wdata_b,
    output reg  [15:0]       rdata_b
);

    // Inferred Block RAM
    (* ram_style = "block" *) reg [15:0] mem [0:DEPTH-1];

    integer i;
    initial begin
        for (i = 0; i < DEPTH; i = i + 1)
            mem[i] = 16'd0;
    end

    // Port A (synchronous read/write, 1-cycle read latency)
    always @(posedge clk25MHz) begin
        if (we_a)
            mem[addr_a] <= wdata_a;
        rdata_a <= mem[addr_a];
    end

    // Port B (synchronous read/write, 1-cycle read latency)
    always @(posedge clk25MHz) begin
        if (we_b)
            mem[addr_b] <= wdata_b;
        rdata_b <= mem[addr_b];
    end

endmodule
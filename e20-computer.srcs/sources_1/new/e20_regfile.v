`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 10:27:05 PM
// Design Name: 
// Module Name: e20_regfile
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A modest implementation of the E20's RegFile (just 8
//              general purpose registers with $0 being immutable) nothing
//              too crazy...
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module e20_regfile (
    input  wire         clk25MHz,
    input  wire         reset,
    input  wire         clear,
    // Write port
    input  wire         we_rf,
    input  wire [2:0]   tgt,
    input  wire [15:0]  tgt_data,
    // Read ports
    input  wire [2:0]   src1,
    input  wire [2:0]   src2,
    output wire [15:0]  src1_data,
    output wire [15:0]  src2_data,
    // Packed debug/trace output for all 8 registers ($7 down to $0)
    output wire [127:0] regs_flat
);

    reg [15:0] regs [0:7];
    integer i;

    always @(posedge clk25MHz) begin
        if (reset || clear) begin
            for (i = 0; i < 8; i = i + 1)
                regs[i] <= 16'd0;
        end else if (we_rf && tgt != 3'd0) begin
            regs[tgt] <= tgt_data;
        end
    end

    assign src1_data = (src1 == 3'd0) ? 16'd0 : regs[src1];
    assign src2_data = (src2 == 3'd0) ? 16'd0 : regs[src2];

    assign regs_flat = {
        regs[7], regs[6], regs[5], regs[4],
        regs[3], regs[2], regs[1], 16'd0
    };

endmodule
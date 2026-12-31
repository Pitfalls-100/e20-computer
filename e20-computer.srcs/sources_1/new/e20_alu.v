`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 09:38:02 PM
// Design Name: 
// Module Name: e20_alu
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A purely structural implementation of the E20's ALU module
//              because (for some strange reason) I was once asked to do
//              this for a homework assignment, so why not 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module e20_alu (
    input  wire [15:0] a,
    input  wire [15:0] b,
    input  wire [2:0]  func_alu,
    output wire [15:0] result,
    output wire        eq
);

    wire [15:0] a_adj = (func_alu == 3'b100) ? b : a;
    wire [15:0] b_adj = (func_alu == 3'b100) ? ~a :
                        (func_alu == 3'b001) ? ~b : b ;
    wire        cin   = (func_alu == 3'b100 || func_alu == 3'b001) ?
                        1'b1 : 1'b0;
    
    wire [15:0] adder_sum;
    wire        cout;
    
    ripple_carry_adder RCA_16 (
        .a    (a_adj),
        .b    (b_adj),
        .cin  (cin),
        .sum  (adder_sum),
        .cout (cout)
    );
    
    // Custom SLT logic courtesy of Dave Tweed on Stack Overflow's EE forum
    wire overflow = ~(a_adj[15] ^ b_adj[15]) & (b_adj[15] ^ adder_sum[15]);
    
    wire [15:0] add_out = adder_sum;
    wire [15:0] sub_out = adder_sum;
    wire [15:0] and_out = a & b;
    wire [15:0] or_out  = a | b;
    wire [15:0] slt_out = {15'd0, ~cout}; // Unsigned a < b
    
    assign result = (func_alu == 3'b000) ? add_out :
                    (func_alu == 3'b001) ? sub_out :
                    (func_alu == 3'b010) ? and_out :
                    (func_alu == 3'b011) ? or_out  :
                    (func_alu == 3'b100) ? slt_out : 16'd0;
                    
    assign eq = ~(|result);

endmodule
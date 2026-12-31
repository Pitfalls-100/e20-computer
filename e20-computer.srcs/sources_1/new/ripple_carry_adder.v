`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 10:02:19 PM
// Design Name: 
// Module Name: ripple_carry_adder
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A rather straight forward implementation of a 16-bit
//              ripple carry adder (I would have done a carry lookahead
//              adder but I personally don't think the speed increase is
//              worth it here, if I was concerned with that I would have
//              just defined the ALU behaviorally)
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module ripple_carry_adder(
    input  [15:0] a,
    input  [15:0] b,
    input         cin,
    output [15:0] sum,
    output        cout 
    );
    
    // Intermediate wires for the ripple carry propagation
    wire         rc1, rc2, rc3, rc4;
    wire         rc5, rc6, rc7, rc8;
    wire         rc9, rc10, rc11, rc12;
    wire         rc13, rc14, rc15;
   
    // First Nibble
    full_adder FA1(a[0], b[0], cin, sum[0], rc1);
    full_adder FA2(a[1], b[1], rc1, sum[1], rc2);
    full_adder FA3(a[2], b[2], rc2, sum[2], rc3);
    full_adder FA4(a[3], b[3], rc3, sum[3], rc4);
   
    // Second Nibble
    full_adder FA5(a[4], b[4], rc4, sum[4], rc5);
    full_adder FA6(a[5], b[5], rc5, sum[5], rc6);
    full_adder FA7(a[6], b[6], rc6, sum[6], rc7);
    full_adder FA8(a[7], b[7], rc7, sum[7], rc8);
   
    // Third Nibble
    full_adder FA9(a[8], b[8], rc8, sum[8], rc9);
    full_adder FA10(a[9], b[9], rc9, sum[9], rc10);
    full_adder FA11(a[10], b[10], rc10, sum[10], rc11);
    full_adder FA12(a[11], b[11], rc11, sum[11], rc12);
   
    // Final Nibble
    full_adder FA13(a[12], b[12], rc12, sum[12], rc13);
    full_adder FA14(a[13], b[13], rc13, sum[13], rc14);
    full_adder FA15(a[14], b[14], rc14, sum[14], rc15);
    full_adder FA16(a[15], b[15], rc15, sum[15], cout);
   
endmodule
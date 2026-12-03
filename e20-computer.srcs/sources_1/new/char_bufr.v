`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls100
// 
// Create Date: 10/24/2026 03:31:40 PM
// Design Name: 
// Module Name: char_bufr
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A character buffer that holds ASCII
//              codes to be displayed within the VGA's
//              viewport (a simplified implementation of
//              a dual port ram)
// 
// Dependencies: ps2_tx.v
// 
// Revision: 
// Revision 0.01 - File Created
// Additional Comments: This file is based on NazaninAzhdari's char_buffer.vhd
// 
//////////////////////////////////////////////////////////////////////////////////


module char_bufr #(
    // Number of columns from the VESA standard
    parameter COL_NUM = 80,
    
    // Number of rows from the VESA standard
    parameter ROW_NUM = 60,
    
    // Size of character ram (buffer) also equal to
    // the maximum number of characters that can be
    // displayed on the screen
    parameter RAM_SIZE = 4800,
    
    // Bit-width needed to represent the RAM address
    // (or the particular character number on screen)
    parameter RAM_BIT_WIDTH = 13
)(
    input                            clk,
    
    // Write port (A)
    input                            write_en,
    input [RAM_BIT_WIDTH - 1:0]      write_addr,

    input [7:0]                      ASCII_code_write,
    
    // Read port (B)
    input                            read_en,
    input [RAM_BIT_WIDTH - 1:0]      read_addr,
    output reg [7:0]                 ASCII_code_read
    );
    
    reg [7:0] ram [0:RAM_SIZE - 1];
    
    /*
    
        RAM initialization (Naz's design dynamically initializes
        the buffer with spaces one pixel position at a time), but
        to optimize the design for my board I need to use BRAM to
        save resources, but implementing Naz's design directly
        prevents BRAM inference...(which is unfortunate since I
        quite like Naz's organization of the buffer logic)
        
    */
    integer ind;
    // The following block will only run once during
    // the FPGA's initialization process (bitstream
    // generation or power on)
    initial begin
        for (ind = 0; ind < RAM_SIZE; ind = ind + 1) begin
            ram[ind] = " ";
        end
    end
        
    // Port A
    always @(posedge clk) begin
        if (write_en) begin
            ram[write_addr] <= ASCII_code_write;
        end
    end
      
    // Port B
    always @(posedge clk) begin
        if (read_en) begin
            ASCII_code_read <= ram[read_addr];
        end
    end
    
//    assign ram_write_addr = ram_column + (ram_row * COL_NUM);
//    assign column = ram_column;
//    assign row = ram_row;
    
endmodule
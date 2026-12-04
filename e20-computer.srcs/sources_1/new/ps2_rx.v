`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls100
// 
// Create Date: 12/03/2026 03:48:13 PM
// Design Name: 
// Module Name: ps2_rx
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: An implementation of a PS/2 packet reciver loosely based on a
//              problem from HDLBits.com
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments: Unlike the HDLBits.com problem, this PS/2 reciever
//                      needs to do some clock syncronization first (since
//                      I'm using a system wide non-standard clock)
// 
//////////////////////////////////////////////////////////////////////////////////


module ps2_rx(
    input clk25MHz,
    input reset,
    input ps2_clk,
    input ps2_data,
    output reg rx_done_tick,
    output [7:0] scancode
    );
    
    // 2-stage syncronization pipeline variables
    reg ps2_clk_sync1, ps2_clk_sync2;
    reg ps2_data_sync1, ps2_data_sync2;
    
    always @(posedge clk25MHz) begin
        /*
          This syncronization process will be similar to my
            two stage pipeline delay in the VGA synchronization
            code
        */
        ps2_clk_sync1 <= ps2_clk;
        ps2_clk_sync2 <= ps2_clk_sync1;
        
        ps2_data_sync1 <= ps2_data;
        ps2_data_sync2 <= ps2_data_sync1;
    end
    
    // Shift register debouncing variables
    reg [7:0] clk_filter = 8'hff; // PS/2 is active low from the Basys3.rm
    reg ps2_clk_clean = 1'b1;
    
    always @(posedge clk25MHz) begin
        // Standard SISO shift register
        clk_filter <= { clk_filter[6:0], ps2_clk_sync2 };
        
        if (reset) begin
            clk_filter <= 8'hff;
            ps2_clk_clean <= 1'b1;
        end
        
        else if (clk_filter == 8'hff) begin
            ps2_clk_clean <= 1'b1;
        end
        
        else if (clk_filter == 8'h00) begin
            ps2_clk_clean <= 1'b0;
        end
        
        else begin
            ps2_clk_clean <= ps2_clk_clean;
        end
    end
    
    // Edge detection variables
    reg ps2_clk_prev;
    wire falling_edge;
    
    /*
        Similiar to the soultion in the HDLBits.com
        problem (I'm just separating the sequential
        and combinational logic a bit more explcitly
        here)
    */
    always @(posedge clk25MHz) begin
        if (reset) begin
            ps2_clk_prev <= 1'b1;
            
        end
        
        else begin
            ps2_clk_prev <= ps2_clk_clean;
        end
    end
    
    assign falling_edge = ps2_clk_prev && ~ps2_clk_clean;
    
    
    // PS/2 dataframe variables
    reg [10:0] shift_reg;
    reg [7:0] rx_data;
    reg [3:0] bits_recieved;
    
    always @(posedge clk25MHz) begin
        /*
            This implementation will be similar to the
            HDLBits.com, I will just be writing it for
            a PS/2 keyboard, so I don't have to worry
            about the x and y position bits
        */
        rx_done_tick <= 1'b0;
        
        if (reset) begin
            bits_recieved <= 4'd0;
            shift_reg <= 11'd0;
            rx_data <= 8'd0;
            rx_done_tick <= 1'b0;
        end
        
        else if (falling_edge) begin
            shift_reg <= { ps2_data_sync2, shift_reg[10:1] };
            
            if (bits_recieved < 4'd10) begin
                bits_recieved <= bits_recieved + 1;
            end
            
            else if (bits_recieved == 4'd10) begin
                bits_recieved <= 0;
                rx_data <= shift_reg[9:2];
                rx_done_tick <= 1'b1;
            end
        end
    end
    
    assign scancode = rx_data;
    
endmodule
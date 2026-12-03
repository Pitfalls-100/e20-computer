`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls100
// 
// Create Date: 11/30/2026 12:37:01 PM
// Design Name: 
// Module Name: display_fsm
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A finite state machine that will control the E20's VGA display
//              "datapath" with 6 frames: start, menu, source, cpu, asm, and 
//              cache (the latter 3 will be implemented during Phase 2 of the
//              project)
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module display_fsm #(
    // Number of characters a line can hold (at maximum)
    parameter CHARS_NUM = 80,
    
    // Number of lines within the viewport of the display
    parameter LINES_NUM = 60,
    
    // Bit-width needed to represent the columns of the display
    parameter COL_BIT_WIDTH = 7,
    
    // Bit-width needed to represent the rows of the display
    parameter ROW_BIT_WIDTH = 6,
    
    // Bit-width needed to represent the cursor (glyph) address on the screen
    parameter BUFR_BIT_WIDTH = 13,
    
    // The maximum number of characters that can be displayed on the screen
    parameter VIEWPORT_SIZE = 4800
)(
    input clk25MHz,
    input reset,
    input [7:0] scancode, ASCII_char,
    input key_is_valid,
    output reg write_en,
    output reg [12:0] write_addr,
    output reg [7:0] ASCII_code_write,
    output [2:0] display_state
    // The remaining 3 frames will be implemented in Phase 2
    );
    
    // Defining states as constants (these should never be changed by 
    // module parameters)
    localparam START = 3'd0;
    localparam MENU = 3'd1;
    localparam SOURCE = 3'd2;
    
    reg [2:0] state;
    reg [2:0] next_state;
    
    
    /* This FSM will be implemented as a conventional Verilog Moore FSM */
    
    // Next-state logic
    always @(*) begin
        case (state)
        
        START : begin
            if (key_is_valid && scancode == 8'h5a) /* Enter Key */ next_state = MENU;
            else next_state = START;
        end
        
        MENU : begin
            if (key_is_valid && scancode == 8'h16) next_state = SOURCE;
            // Additional conditional statements (else if) will be added in phase 2
            else if (key_is_valid && scancode == 8'h76) /* 1 Key */ next_state = START;
            else next_state = MENU;
        end
        
        SOURCE : begin
            if (key_is_valid && scancode == 8'h76) /* Esc Key */ next_state = MENU;
            else next_state = SOURCE;
        end        
        
        default : next_state = state;
        
        endcase
    end
    
    // Sequential state control
    always @(posedge clk25MHz) begin
        if (reset) begin
            state <= START;
        end
        
        else begin
            state <= next_state;
        end
    end
    
    // Modified from old char_bufr.v implementation
    reg [COL_BIT_WIDTH - 1:0] cursor_col = 0;
    reg [ROW_BIT_WIDTH - 1:0] cursor_row = 0;
    
    // New variables needed to differentiate cursor operation
    // between display states
    reg static_frame;
    reg [12:0] screen_addr;
    
    // Sequential VGA display output logic
    always @(posedge clk25MHz) begin
        // Default positive edge triggered deassertion
        write_en <= 1'b0;
        
        if (reset || next_state != state) begin
            static_frame <= 1'b1;
            cursor_row <= 0;
            cursor_col <= 0;
            screen_addr <= 0;
        end
        
        else if (static_frame) begin
            if (screen_addr > 0) begin
                write_en <= 1'b1;
            end
            
            write_addr <= screen_addr - 1;
            
            // Entering a dynamic frame
            if (screen_addr == VIEWPORT_SIZE) begin
                static_frame <= 1'b0;
            end
            
            // Remaining in a static frame
            else begin
                screen_addr <= screen_addr + 1;
            end
            
            // Output logic for both static and dynamic text display
            
            case (state)
            
            START : begin
                
                case (screen_addr)
                13'd2266: ASCII_code_write <= "W";
                13'd2267: ASCII_code_write <= "e";
                13'd2268: ASCII_code_write <= "l";
                13'd2269: ASCII_code_write <= "c";
                13'd2270: ASCII_code_write <= "o";
                13'd2271: ASCII_code_write <= "m";
                13'd2272: ASCII_code_write <= "e";
                // default case handles space here
                13'd2274: ASCII_code_write <= "t";
                13'd2275: ASCII_code_write <= "o";
                // default case handles space here
                13'd2277: ASCII_code_write <= "t";
                13'd2278: ASCII_code_write <= "h";
                13'd2279: ASCII_code_write <= "e";
                // default case handles space here
                13'd2281: ASCII_code_write <= "E";
                13'd2282: ASCII_code_write <= "2";
                13'd2283: ASCII_code_write <= "0";
                // default case handles space here
                13'd2285: ASCII_code_write <= "C";
                13'd2286: ASCII_code_write <= "o";
                13'd2287: ASCII_code_write <= "m";
                13'd2288: ASCII_code_write <= "p";
                13'd2289: ASCII_code_write <= "u";
                13'd2290: ASCII_code_write <= "t";
                13'd2291: ASCII_code_write <= "e";
                13'd2292: ASCII_code_write <= "r";
                13'd2293: ASCII_code_write <= "!";
                
                13'd2352: ASCII_code_write <= "(";
                13'd2353: ASCII_code_write <= "p";
                13'd2354: ASCII_code_write <= "r";
                13'd2355: ASCII_code_write <= "e";
                13'd2356: ASCII_code_write <= "-";
                13'd2357: ASCII_code_write <= "A";
                13'd2358: ASCII_code_write <= "l";
                13'd2359: ASCII_code_write <= "p";
                13'd2360: ASCII_code_write <= "h";
                13'd2361: ASCII_code_write <= "a";
                //default case handles space here
                13'd2363: ASCII_code_write <= "v";
                13'd2364: ASCII_code_write <= "e";
                13'd2365: ASCII_code_write <= "r";
                13'd2366: ASCII_code_write <= ".";
                13'd2367: ASCII_code_write <= ")";
                
                default: ASCII_code_write <= " ";
                endcase
            end
        
            MENU : begin
                
                case (screen_addr)
                13'd2: ASCII_code_write <= "H";
                13'd3: ASCII_code_write <= "e";
                13'd4: ASCII_code_write <= "l";
                13'd5: ASCII_code_write <= "l";
                13'd6: ASCII_code_write <= "o";
                // default case handles space here
                13'd8: ASCII_code_write <= "u";
                13'd9: ASCII_code_write <= "s";
                13'd10: ASCII_code_write <= "e";
                13'd11: ASCII_code_write <= "r";
                13'd12: ASCII_code_write <= ",";
                // default case handles space here
                13'd14: ASCII_code_write <= "t";
                13'd15: ASCII_code_write <= "h";
                13'd16: ASCII_code_write <= "e";
                // default case handles space here
                13'd18: ASCII_code_write <= "s";
                13'd19: ASCII_code_write <= "o";
                13'd20: ASCII_code_write <= "l";
                13'd21: ASCII_code_write <= "e";
                // default case handles space here
                13'd23: ASCII_code_write <= "p";
                13'd24: ASCII_code_write <= "u";
                13'd25: ASCII_code_write <= "r";
                13'd26: ASCII_code_write <= "p";
                13'd27: ASCII_code_write <= "o";
                13'd28: ASCII_code_write <= "s";
                13'd29: ASCII_code_write <= "e";
                // default case handles space here
                13'd30: ASCII_code_write <= "o";
                13'd31: ASCII_code_write <= "f";
                // default case handles space here
                13'd33: ASCII_code_write <= "t";
                13'd34: ASCII_code_write <= "h";
                13'd35: ASCII_code_write <= "i";
                13'd36: ASCII_code_write <= "s";
                // default case handles space here
                13'd38: ASCII_code_write <= "c";
                13'd39: ASCII_code_write <= "o";
                13'd40: ASCII_code_write <= "m";
                13'd41: ASCII_code_write <= "p";
                13'd42: ASCII_code_write <= "u";
                13'd43: ASCII_code_write <= "t";
                13'd44: ASCII_code_write <= "e";
                13'd45: ASCII_code_write <= "r";
                // default case handles space here
                13'd47: ASCII_code_write <= "i";
                13'd48: ASCII_code_write <= "s";
                // default case handles space here
                13'd50: ASCII_code_write <= "t";
                13'd51: ASCII_code_write <= "o";
                // default case handles space here
                13'd53: ASCII_code_write <= "e";
                13'd54: ASCII_code_write <= "n";
                13'd55: ASCII_code_write <= "c";
                13'd56: ASCII_code_write <= "o";
                13'd57: ASCII_code_write <= "d";
                13'd58: ASCII_code_write <= "e";
                // default case handles space here
                13'd60: ASCII_code_write <= "a";
                13'd61: ASCII_code_write <= "n";
                13'd62: ASCII_code_write <= "d";
                // default case handles space here
                13'd64: ASCII_code_write <= "r";
                13'd65: ASCII_code_write <= "u";
                13'd66: ASCII_code_write <= "n";
                // default case handles space here
                13'd68: ASCII_code_write <= "v";
                13'd69: ASCII_code_write <= "a";
                13'd70: ASCII_code_write <= "l";
                13'd71: ASCII_code_write <= "i";
                13'd72: ASCII_code_write <= "d";
                // default case handles space here
                13'd74: ASCII_code_write <= "E";
                13'd75: ASCII_code_write <= "2";
                13'd76: ASCII_code_write <= "0";
                
                13'd81: ASCII_code_write <= "a";
                13'd82: ASCII_code_write <= "s";
                13'd83: ASCII_code_write <= "s";
                13'd84: ASCII_code_write <= "e";
                13'd85: ASCII_code_write <= "m";
                13'd86: ASCII_code_write <= "b";
                13'd87: ASCII_code_write <= "l";
                13'd88: ASCII_code_write <= "y";
                // default case handles space here
                13'd90: ASCII_code_write <= "i";
                13'd91: ASCII_code_write <= "n";
                13'd92: ASCII_code_write <= "s";
                13'd93: ASCII_code_write <= "t";
                13'd94: ASCII_code_write <= "r";
                13'd95: ASCII_code_write <= "u";
                13'd96: ASCII_code_write <= "c";
                13'd97: ASCII_code_write <= "t";
                13'd98: ASCII_code_write <= "i";
                13'd99: ASCII_code_write <= "o";
                13'd100: ASCII_code_write <= "n";
                // default case handles space here
                13'd102: ASCII_code_write <= "c";
                13'd103: ASCII_code_write <= "o";
                13'd104: ASCII_code_write <= "d";
                13'd105: ASCII_code_write <= "e";
                13'd106: ASCII_code_write <= ",";
                // default case handles space here
                13'd108: ASCII_code_write <= "u";
                13'd109: ASCII_code_write <= "s";
                13'd110: ASCII_code_write <= "e";
                // default case handles space here
                13'd112: ASCII_code_write <= "t";
                13'd113: ASCII_code_write <= "h";
                13'd114: ASCII_code_write <= "e";
                // default case handles space here
                13'd116: ASCII_code_write <= "n";
                13'd117: ASCII_code_write <= "u";
                13'd118: ASCII_code_write <= "m";
                13'd119: ASCII_code_write <= "e";
                13'd120: ASCII_code_write <= "r";
                13'd121: ASCII_code_write <= "i";
                13'd122: ASCII_code_write <= "c";
                13'd123: ASCII_code_write <= "a";
                13'd124: ASCII_code_write <= "l";
                // default case handles space here
                13'd126: ASCII_code_write <= "k";
                13'd127: ASCII_code_write <= "e";
                13'd128: ASCII_code_write <= "y";
                13'd129: ASCII_code_write <= "s";
                // default case handles space here
                13'd131: ASCII_code_write <= "l";
                13'd132: ASCII_code_write <= "i";
                13'd133: ASCII_code_write <= "s";
                13'd134: ASCII_code_write <= "t";
                13'd135: ASCII_code_write <= "e";
                13'd136: ASCII_code_write <= "d";
                // default case handles space here
                13'd138: ASCII_code_write <= "b";
                13'd139: ASCII_code_write <= "e";
                13'd140: ASCII_code_write <= "l";
                13'd141: ASCII_code_write <= "o";
                13'd142: ASCII_code_write <= "w";
                // default case handles space here
                13'd144: ASCII_code_write <= "t";
                13'd145: ASCII_code_write <= "o";
                // default case handles space here
                13'd147: ASCII_code_write <= "n";
                13'd148: ASCII_code_write <= "a";
                13'd149: ASCII_code_write <= "v";
                13'd150: ASCII_code_write <= "i";
                13'd151: ASCII_code_write <= "g";
                13'd152: ASCII_code_write <= "a";
                13'd153: ASCII_code_write <= "t";
                13'd154: ASCII_code_write <= "e";
                // default case handles space here
                13'd156: ASCII_code_write <= "t";
                13'd157: ASCII_code_write <= "h";
                13'd158: ASCII_code_write <= "e";
                
                13'd173: ASCII_code_write <= "c";
                13'd174: ASCII_code_write <= "o";
                13'd175: ASCII_code_write <= "m";
                13'd176: ASCII_code_write <= "p";
                13'd177: ASCII_code_write <= "u";
                13'd178: ASCII_code_write <= "t";
                13'd179: ASCII_code_write <= "e";
                13'd180: ASCII_code_write <= "r";
                // default case handles space here
                13'd182: ASCII_code_write <= "(";
                13'd183: ASCII_code_write <= "t";
                13'd184: ASCII_code_write <= "o";
                // default case handles space here
                13'd186: ASCII_code_write <= "r";
                13'd187: ASCII_code_write <= "e";
                13'd188: ASCII_code_write <= "t";
                13'd189: ASCII_code_write <= "u";
                13'd190: ASCII_code_write <= "r";
                13'd191: ASCII_code_write <= "n";
                // default case handles space here
                13'd193: ASCII_code_write <= "t";
                13'd194: ASCII_code_write <= "o";
                // default case handles space here
                13'd196: ASCII_code_write <= "t";
                13'd197: ASCII_code_write <= "h";
                13'd198: ASCII_code_write <= "e";
                // default case handles space here
                13'd200: ASCII_code_write <= "m";
                13'd201: ASCII_code_write <= "e";
                13'd202: ASCII_code_write <= "n";
                13'd203: ASCII_code_write <= "u";
                // default case handles space here
                13'd205: ASCII_code_write <= "p";
                13'd206: ASCII_code_write <= "r";
                13'd207: ASCII_code_write <= "e";
                13'd208: ASCII_code_write <= "s";
                13'd209: ASCII_code_write <= "s";
                // default case handles space here
                13'd211: ASCII_code_write <= "t";
                13'd212: ASCII_code_write <= "h";
                13'd213: ASCII_code_write <= "e";
                // default case handles space here
                13'd215: ASCII_code_write <= "E";
                13'd216: ASCII_code_write <= "s";
                13'd217: ASCII_code_write <= "c";
                // default case handles space here
                13'd219: ASCII_code_write <= "k";
                13'd220: ASCII_code_write <= "e";
                13'd221: ASCII_code_write <= "y";
                13'd222: ASCII_code_write <= ".";
                13'd223: ASCII_code_write <= ".";
                13'd224: ASCII_code_write <= ".";
                13'd225: ASCII_code_write <= ")";
                
                13'd2433: ASCII_code_write <= "1";
                13'd2434: ASCII_code_write <= ":";
                // default case handles space here
                13'd2436: ASCII_code_write <= "E";
                13'd2437: ASCII_code_write <= "d";
                13'd2438: ASCII_code_write <= "i";
                13'd2439: ASCII_code_write <= "t";
                // default case handles space here
                13'd2441: ASCII_code_write <= "S";
                13'd2442: ASCII_code_write <= "o";
                13'd2443: ASCII_code_write <= "u";
                13'd2444: ASCII_code_write <= "r";
                13'd2445: ASCII_code_write <= "c";
                13'd2446: ASCII_code_write <= "e";
                        
                default: ASCII_code_write <= " ";
                endcase
            end
            
            SOURCE : begin
                // Clearing the screen
                ASCII_code_write <= " ";
            end
            
            endcase
        end
        
        // Reimplementation of an old char_bufr.v's ram logic
        else if (state == SOURCE) begin
            /*
                Esc is ignored as it is a control sequence
                character that should never be written (to
                neither the screen nor buffer)
            */
            if (key_is_valid && scancode != 8'h76) begin
                // ASCII 0x08 = BACKSPACE
                if (ASCII_char == 8'h08) begin
                    /*
                        Overwrite current address with whitespace
                        (must ensure the cursor is not at (0,0) because
                        the user can't be trusted...)
                    */
                    if (cursor_col > 0) begin
                        write_en <= 1'b1;
                        // Move cursor to previous character
                        cursor_col <= cursor_col - 1;
                        cursor_row <= cursor_row;
                        write_addr <= (cursor_row * CHARS_NUM) + (cursor_col - 1);
                        ASCII_code_write <= " ";
                    end
                        
                    else begin
                        if (cursor_row > 0) begin
                            write_en <= 1'b1;
                            /*
                                Currently on the start of a new
                                line, need to move the cursor
                                one and to the end of the prevous
                                line...
                            */
                            cursor_row <= cursor_row - 1;
                            cursor_col <= CHARS_NUM - 1;
                            write_addr <= ((cursor_row - 1) * CHARS_NUM) + (CHARS_NUM - 1);
                            ASCII_code_write <= " ";
                        end
                    end
                end
                
                else if (ASCII_char == 8'h0d) begin
                    // ASCII 0x0D = ENTER (Carrige Return)
                            
                    /*
                        write_en is currently deasserted so that
                        this ASCII character (control sequence) is
                        never written to the screen (because it can't
                        be displayed by a bitmap)
                    */
                            
                    if (cursor_row < LINES_NUM - 1) begin
                    // Go to the start of a new line (row)
                    cursor_col <= 0;
                    cursor_row <= cursor_row + 1;
                    end
                end
                        
                else begin
                    write_en <= 1'b1;
                    // Any other (printable) character
                    ASCII_code_write <= ASCII_char;
                    write_addr <= (cursor_row * CHARS_NUM) + cursor_col;
                    
                    if (cursor_col < CHARS_NUM - 1) begin
                        // Increment cursor to next empty space
                        cursor_col <= cursor_col + 1;
                        cursor_row <= cursor_row;
                    end
                            
                    else begin
                        if (cursor_row < LINES_NUM - 1) begin
                            // Increment cursor to start of new line
                            cursor_col <= 0;
                            cursor_row <= cursor_row + 1;
                        end
                    end
                end
            end
        end
    end
    
    // Adding external state visibility (for a mux bus implementation)
    assign display_state = state;
    
endmodule

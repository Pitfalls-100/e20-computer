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
    
    // Number of lines within the internal character buffer of the display
    parameter LINES_NUM = 120,
    
    // Bit-width needed to represent the columns of the viewport
    parameter COL_BIT_WIDTH = 7,
    
    // Bit-width needed to represent the rows of the character buffer
    parameter ROW_BIT_WIDTH = 7,
    
    // Bit-width of the character buffer's size
    parameter BUFR_BIT_WIDTH = 14,
    
    // The maximum number of characters that can be held in the character buffer
    parameter BUFR_SIZE = 9600
)(
    input clk25MHz,
    input reset,
    input [7:0] scancode, ASCII_char,
    input key_is_valid,
    output reg write_en,
    output reg [BUFR_BIT_WIDTH - 1:0] write_addr,
    output reg [7:0] ASCII_code_write,
    output [2:0] display_state,
    output [COL_BIT_WIDTH - 1:0] glyph_pix_col,
    output [ROW_BIT_WIDTH - 1:0] glyph_pix_row,
    output reg [6:0] viewport_scroll_top_row
    // The remaining 3 frames will be implemented in Phase 2
    );
    
    // Internal constant for VESA VGA viewport lines
    localparam NUM_VIEWPORT_LINES = 7'd59;
    
    // Defining states as internal constants
    localparam BOOTUP = 3'd0;
    localparam START  = 3'd1;
    localparam MENU   = 3'd2;
    localparam SOURCE = 3'd3;

    // 3.0-second bootup timer at 25 MHz (75,000,000 cycles)
    localparam BOOT_DURATION = 27'd75_000_000;
    reg [26:0] boot_timer;
    
    reg [2:0] state;
    reg [2:0] next_state;

    // Modified from old char_bufr.v implementation
    reg [COL_BIT_WIDTH - 1:0] cursor_col = 0;
    reg [ROW_BIT_WIDTH - 1:0] cursor_row = 0;
    
    // New variables needed to differentiate cursor operation
    // between display states
    reg static_frame;
    reg [13:0] screen_addr;

    // Bootup duration counter (starts once static frame write finishes)
    always @(posedge clk25MHz) begin
        if (reset || state != BOOTUP) begin
            boot_timer <= 27'd0;
        end
        else if (!static_frame && boot_timer < BOOT_DURATION) begin
            boot_timer <= boot_timer + 27'd1;
        end
    end
    
    /* This FSM will be implemented as a conventional Verilog Moore FSM */
    
    // Next-state logic
    always @(*) begin
        case (state)

        BOOTUP : begin
            if (!static_frame && (boot_timer >= BOOT_DURATION || (key_is_valid && scancode == 8'h5a)))
                next_state = START;
            else
                next_state = BOOTUP;
        end
        
        START : begin
            if (key_is_valid && scancode == 8'h5a) /* Enter Key */ next_state = MENU;
            else next_state = START;
        end
        
        MENU : begin
            if (key_is_valid && scancode == 8'h16) /* 1 key */ next_state = SOURCE;
            // Additional conditional statements (else if) will be added in phase 2
            else if (key_is_valid && scancode == 8'h76) /* Esc Key */ next_state = START;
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
            state <= BOOTUP;
        end
        
        else begin
            state <= next_state;
        end
    end
    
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
            if (screen_addr == BUFR_SIZE) begin
                static_frame <= 1'b0;
            end
            
            // Remaining in a static frame
            else begin
                screen_addr <= screen_addr + 1;
            end
            
            // Output logic for both static and dynamic text display
            case (state)

            BOOTUP : begin
                case (screen_addr)
                // Horizontally centered "An" at Row 24, Cols 39-40
                14'd1959: ASCII_code_write <= "A";
                14'd1960: ASCII_code_write <= "n";

                // NYU | TANDON Lockup (35x5 tiles) at Rows 27..31, Cols 22..56
                14'd2182: ASCII_code_write <= 8'h80;
                14'd2183: ASCII_code_write <= 8'h81;
                14'd2184: ASCII_code_write <= 8'h81;
                14'd2185: ASCII_code_write <= 8'h81;
                14'd2186: ASCII_code_write <= 8'h81;
                14'd2187: ASCII_code_write <= 8'h82;
                14'd2198: ASCII_code_write <= 8'h83;
                14'd2262: ASCII_code_write <= 8'h84;
                14'd2263: ASCII_code_write <= 8'h85;
                14'd2264: ASCII_code_write <= 8'h86;
                14'd2265: ASCII_code_write <= 8'h87;
                14'd2266: ASCII_code_write <= 8'h81;
                14'd2267: ASCII_code_write <= 8'h82;
                14'd2268: ASCII_code_write <= 8'h88;
                14'd2269: ASCII_code_write <= 8'h89;
                14'd2270: ASCII_code_write <= 8'h8A;
                14'd2271: ASCII_code_write <= 8'h8B;
                14'd2272: ASCII_code_write <= 8'h8C;
                14'd2273: ASCII_code_write <= 8'h8D;
                14'd2274: ASCII_code_write <= 8'h8A;
                14'd2276: ASCII_code_write <= 8'h8E;
                14'd2278: ASCII_code_write <= 8'h82;
                14'd2279: ASCII_code_write <= 8'h8F;
                14'd2280: ASCII_code_write <= 8'h90;
                14'd2281: ASCII_code_write <= 8'h91;
                14'd2282: ASCII_code_write <= 8'h92;
                14'd2283: ASCII_code_write <= 8'h93;
                14'd2284: ASCII_code_write <= 8'h94;
                14'd2285: ASCII_code_write <= 8'h95;
                14'd2286: ASCII_code_write <= 8'h96;
                14'd2287: ASCII_code_write <= 8'h97;
                14'd2288: ASCII_code_write <= 8'h98;
                14'd2289: ASCII_code_write <= 8'h99;
                14'd2290: ASCII_code_write <= 8'h9A;
                14'd2291: ASCII_code_write <= 8'h9B;
                14'd2292: ASCII_code_write <= 8'h9C;
                14'd2293: ASCII_code_write <= 8'h9D;
                14'd2294: ASCII_code_write <= 8'h9E;
                14'd2295: ASCII_code_write <= 8'h9F;
                14'd2296: ASCII_code_write <= 8'hA0;
                14'd2342: ASCII_code_write <= 8'h84;
                14'd2343: ASCII_code_write <= 8'hA1;
                14'd2344: ASCII_code_write <= 8'hA2;
                14'd2345: ASCII_code_write <= 8'hA3;
                14'd2346: ASCII_code_write <= 8'h81;
                14'd2347: ASCII_code_write <= 8'h82;
                14'd2348: ASCII_code_write <= 8'hA4;
                14'd2349: ASCII_code_write <= 8'hA5;
                14'd2350: ASCII_code_write <= 8'hA6;
                14'd2351: ASCII_code_write <= 8'hA7;
                14'd2352: ASCII_code_write <= 8'hA8;
                14'd2353: ASCII_code_write <= 8'hA9;
                14'd2354: ASCII_code_write <= 8'hAA;
                14'd2356: ASCII_code_write <= 8'hAB;
                14'd2358: ASCII_code_write <= 8'h82;
                14'd2360: ASCII_code_write <= 8'hA4;
                14'd2362: ASCII_code_write <= 8'hAC;
                14'd2363: ASCII_code_write <= 8'hAD;
                14'd2364: ASCII_code_write <= 8'hAE;
                14'd2365: ASCII_code_write <= 8'hAF;
                14'd2366: ASCII_code_write <= 8'hB0;
                14'd2367: ASCII_code_write <= 8'hB1;
                14'd2368: ASCII_code_write <= 8'hB2;
                14'd2369: ASCII_code_write <= 8'hB3;
                14'd2370: ASCII_code_write <= 8'hB4;
                14'd2371: ASCII_code_write <= 8'hB5;
                14'd2373: ASCII_code_write <= 8'hB6;
                14'd2374: ASCII_code_write <= 8'hA4;
                14'd2375: ASCII_code_write <= 8'hB7;
                14'd2376: ASCII_code_write <= 8'hB8;
                14'd2422: ASCII_code_write <= 8'h84;
                14'd2423: ASCII_code_write <= 8'h81;
                14'd2424: ASCII_code_write <= 8'hB9;
                14'd2425: ASCII_code_write <= 8'h81;
                14'd2426: ASCII_code_write <= 8'h81;
                14'd2427: ASCII_code_write <= 8'h82;
                14'd2428: ASCII_code_write <= 8'hA4;
                14'd2429: ASCII_code_write <= 8'hBA;
                14'd2430: ASCII_code_write <= 8'hBB;
                14'd2432: ASCII_code_write <= 8'hAA;
                14'd2434: ASCII_code_write <= 8'hBC;
                14'd2435: ASCII_code_write <= 8'hBD;
                14'd2436: ASCII_code_write <= 8'hBE;
                14'd2438: ASCII_code_write <= 8'h82;
                14'd2440: ASCII_code_write <= 8'hA4;
                14'd2441: ASCII_code_write <= 8'hBF;
                14'd2442: ASCII_code_write <= 8'hC0;
                14'd2443: ASCII_code_write <= 8'hC1;
                14'd2444: ASCII_code_write <= 8'hC2;
                14'd2445: ASCII_code_write <= 8'hC3;
                14'd2446: ASCII_code_write <= 8'hC4;
                14'd2447: ASCII_code_write <= 8'hB1;
                14'd2448: ASCII_code_write <= 8'hC5;
                14'd2449: ASCII_code_write <= 8'hC6;
                14'd2450: ASCII_code_write <= 8'hC7;
                14'd2451: ASCII_code_write <= 8'hC8;
                14'd2452: ASCII_code_write <= 8'hC9;
                14'd2453: ASCII_code_write <= 8'hCA;
                14'd2454: ASCII_code_write <= 8'hA4;
                14'd2455: ASCII_code_write <= 8'hCB;
                14'd2456: ASCII_code_write <= 8'hCC;
                14'd2502: ASCII_code_write <= 8'h84;
                14'd2503: ASCII_code_write <= 8'h81;
                14'd2504: ASCII_code_write <= 8'hCD;
                14'd2505: ASCII_code_write <= 8'h81;
                14'd2506: ASCII_code_write <= 8'h81;
                14'd2507: ASCII_code_write <= 8'h82;
                14'd2518: ASCII_code_write <= 8'h82;

                // Horizontally centered "Computer System" at Row 34, Cols 32-46
                14'd2752: ASCII_code_write <= "C";
                14'd2753: ASCII_code_write <= "o";
                14'd2754: ASCII_code_write <= "m";
                14'd2755: ASCII_code_write <= "p";
                14'd2756: ASCII_code_write <= "u";
                14'd2757: ASCII_code_write <= "t";
                14'd2758: ASCII_code_write <= "e";
                14'd2759: ASCII_code_write <= "r";
                14'd2760: ASCII_code_write <= " ";
                14'd2761: ASCII_code_write <= "S";
                14'd2762: ASCII_code_write <= "y";
                14'd2763: ASCII_code_write <= "s";
                14'd2764: ASCII_code_write <= "t";
                14'd2765: ASCII_code_write <= "e";
                14'd2766: ASCII_code_write <= "m";

                default: ASCII_code_write <= " ";
                endcase
            end
            
            START : begin
                
                case (screen_addr)
                14'd2266: ASCII_code_write <= "W";
                14'd2267: ASCII_code_write <= "e";
                14'd2268: ASCII_code_write <= "l";
                14'd2269: ASCII_code_write <= "c";
                14'd2270: ASCII_code_write <= "o";
                14'd2271: ASCII_code_write <= "m";
                14'd2272: ASCII_code_write <= "e";
                // default case handles space here
                14'd2274: ASCII_code_write <= "t";
                14'd2275: ASCII_code_write <= "o";
                // default case handles space here
                14'd2277: ASCII_code_write <= "t";
                14'd2278: ASCII_code_write <= "h";
                14'd2279: ASCII_code_write <= "e";
                // default case handles space here
                14'd2281: ASCII_code_write <= "E";
                14'd2282: ASCII_code_write <= "2";
                14'd2283: ASCII_code_write <= "0";
                // default case handles space here
                14'd2285: ASCII_code_write <= "C";
                14'd2286: ASCII_code_write <= "o";
                14'd2287: ASCII_code_write <= "m";
                14'd2288: ASCII_code_write <= "p";
                14'd2289: ASCII_code_write <= "u";
                14'd2290: ASCII_code_write <= "t";
                14'd2291: ASCII_code_write <= "e";
                14'd2292: ASCII_code_write <= "r";
                14'd2293: ASCII_code_write <= "!";
                
                14'd2352: ASCII_code_write <= "(";
                14'd2353: ASCII_code_write <= "p";
                14'd2354: ASCII_code_write <= "r";
                14'd2355: ASCII_code_write <= "e";
                14'd2356: ASCII_code_write <= "-";
                14'd2357: ASCII_code_write <= "A";
                14'd2358: ASCII_code_write <= "l";
                14'd2359: ASCII_code_write <= "p";
                14'd2360: ASCII_code_write <= "h";
                14'd2361: ASCII_code_write <= "a";
                //default case handles space here
                14'd2363: ASCII_code_write <= "v";
                14'd2364: ASCII_code_write <= "e";
                14'd2365: ASCII_code_write <= "r";
                14'd2366: ASCII_code_write <= ".";
                14'd2367: ASCII_code_write <= ")";
                
                default: ASCII_code_write <= " ";
                endcase
            end
        
            MENU : begin
                
                case (screen_addr)
                14'd2: ASCII_code_write <= "H";
                14'd3: ASCII_code_write <= "e";
                14'd4: ASCII_code_write <= "l";
                14'd5: ASCII_code_write <= "l";
                14'd6: ASCII_code_write <= "o";
                // default case handles space here
                14'd8: ASCII_code_write <= "u";
                14'd9: ASCII_code_write <= "s";
                14'd10: ASCII_code_write <= "e";
                14'd11: ASCII_code_write <= "r";
                14'd12: ASCII_code_write <= ",";
                // default case handles space here
                14'd14: ASCII_code_write <= "t";
                14'd15: ASCII_code_write <= "h";
                14'd16: ASCII_code_write <= "e";
                // default case handles space here
                14'd18: ASCII_code_write <= "s";
                14'd19: ASCII_code_write <= "o";
                14'd20: ASCII_code_write <= "l";
                14'd21: ASCII_code_write <= "e";
                // default case handles space here
                14'd23: ASCII_code_write <= "p";
                14'd24: ASCII_code_write <= "u";
                14'd25: ASCII_code_write <= "r";
                14'd26: ASCII_code_write <= "p";
                14'd27: ASCII_code_write <= "o";
                14'd28: ASCII_code_write <= "s";
                14'd29: ASCII_code_write <= "e";
                // default case handles space here
                14'd31: ASCII_code_write <= "o";
                14'd32: ASCII_code_write <= "f";
                // default case handles space here
                14'd34: ASCII_code_write <= "t";
                14'd35: ASCII_code_write <= "h";
                14'd36: ASCII_code_write <= "i";
                14'd37: ASCII_code_write <= "s";
                // default case handles space here
                14'd39: ASCII_code_write <= "c";
                14'd40: ASCII_code_write <= "o";
                14'd41: ASCII_code_write <= "m";
                14'd42: ASCII_code_write <= "p";
                14'd43: ASCII_code_write <= "u";
                14'd44: ASCII_code_write <= "t";
                14'd45: ASCII_code_write <= "e";
                14'd46: ASCII_code_write <= "r";
                // default case handles space here
                14'd48: ASCII_code_write <= "i";
                14'd49: ASCII_code_write <= "s";
                // default case handles space here
                14'd51: ASCII_code_write <= "t";
                14'd52: ASCII_code_write <= "o";
                // default case handles space here
                14'd54: ASCII_code_write <= "e";
                14'd55: ASCII_code_write <= "n";
                14'd56: ASCII_code_write <= "c";
                14'd57: ASCII_code_write <= "o";
                14'd58: ASCII_code_write <= "d";
                14'd59: ASCII_code_write <= "e";
                // default case handles space here
                14'd61: ASCII_code_write <= "a";
                14'd62: ASCII_code_write <= "n";
                14'd63: ASCII_code_write <= "d";
                // default case handles space here
                14'd65: ASCII_code_write <= "r";
                14'd66: ASCII_code_write <= "u";
                14'd67: ASCII_code_write <= "n";
                // default case handles space here
                14'd69: ASCII_code_write <= "v";
                14'd70: ASCII_code_write <= "a";
                14'd71: ASCII_code_write <= "l";
                14'd72: ASCII_code_write <= "i";
                14'd73: ASCII_code_write <= "d";
                // default case handles space here
                14'd75: ASCII_code_write <= "E";
                14'd76: ASCII_code_write <= "2";
                14'd77: ASCII_code_write <= "0";
                
                14'd81: ASCII_code_write <= "a";
                14'd82: ASCII_code_write <= "s";
                14'd83: ASCII_code_write <= "s";
                14'd84: ASCII_code_write <= "e";
                14'd85: ASCII_code_write <= "m";
                14'd86: ASCII_code_write <= "b";
                14'd87: ASCII_code_write <= "l";
                14'd88: ASCII_code_write <= "y";
                // default case handles space here
                14'd90: ASCII_code_write <= "i";
                14'd91: ASCII_code_write <= "n";
                14'd92: ASCII_code_write <= "s";
                14'd93: ASCII_code_write <= "t";
                14'd94: ASCII_code_write <= "r";
                14'd95: ASCII_code_write <= "u";
                14'd96: ASCII_code_write <= "c";
                14'd97: ASCII_code_write <= "t";
                14'd98: ASCII_code_write <= "i";
                14'd99: ASCII_code_write <= "o";
                14'd100: ASCII_code_write <= "n";
                // default case handles space here
                14'd102: ASCII_code_write <= "c";
                14'd103: ASCII_code_write <= "o";
                14'd104: ASCII_code_write <= "d";
                14'd105: ASCII_code_write <= "e";
                14'd106: ASCII_code_write <= ",";
                // default case handles space here
                14'd108: ASCII_code_write <= "u";
                14'd109: ASCII_code_write <= "s";
                14'd110: ASCII_code_write <= "e";
                // default case handles space here
                14'd112: ASCII_code_write <= "t";
                14'd113: ASCII_code_write <= "h";
                14'd114: ASCII_code_write <= "e";
                // default case handles space here
                14'd116: ASCII_code_write <= "n";
                14'd117: ASCII_code_write <= "u";
                14'd118: ASCII_code_write <= "m";
                14'd119: ASCII_code_write <= "e";
                14'd120: ASCII_code_write <= "r";
                14'd121: ASCII_code_write <= "i";
                14'd122: ASCII_code_write <= "c";
                14'd123: ASCII_code_write <= "a";
                14'd124: ASCII_code_write <= "l";
                // default case handles space here
                14'd126: ASCII_code_write <= "k";
                14'd127: ASCII_code_write <= "e";
                14'd128: ASCII_code_write <= "y";
                14'd129: ASCII_code_write <= "s";
                // default case handles space here
                14'd131: ASCII_code_write <= "l";
                14'd132: ASCII_code_write <= "i";
                14'd133: ASCII_code_write <= "s";
                14'd134: ASCII_code_write <= "t";
                14'd135: ASCII_code_write <= "e";
                14'd136: ASCII_code_write <= "d";
                // default case handles space here
                14'd138: ASCII_code_write <= "b";
                14'd139: ASCII_code_write <= "e";
                14'd140: ASCII_code_write <= "l";
                14'd141: ASCII_code_write <= "o";
                14'd142: ASCII_code_write <= "w";
                // default case handles space here
                14'd144: ASCII_code_write <= "t";
                14'd145: ASCII_code_write <= "o";
                // default case handles space here
                14'd147: ASCII_code_write <= "n";
                14'd148: ASCII_code_write <= "a";
                14'd149: ASCII_code_write <= "v";
                14'd150: ASCII_code_write <= "i";
                14'd151: ASCII_code_write <= "g";
                14'd152: ASCII_code_write <= "a";
                14'd153: ASCII_code_write <= "t";
                14'd154: ASCII_code_write <= "e";
                // default case handles space here
                14'd156: ASCII_code_write <= "t";
                14'd157: ASCII_code_write <= "h";
                14'd158: ASCII_code_write <= "e";
                
                14'd173: ASCII_code_write <= "c";
                14'd174: ASCII_code_write <= "o";
                14'd175: ASCII_code_write <= "m";
                14'd176: ASCII_code_write <= "p";
                14'd177: ASCII_code_write <= "u";
                14'd178: ASCII_code_write <= "t";
                14'd179: ASCII_code_write <= "e";
                14'd180: ASCII_code_write <= "r";
                // default case handles space here
                14'd182: ASCII_code_write <= "(";
                14'd183: ASCII_code_write <= "t";
                14'd184: ASCII_code_write <= "o";
                // default case handles space here
                14'd186: ASCII_code_write <= "r";
                14'd187: ASCII_code_write <= "e";
                14'd188: ASCII_code_write <= "t";
                14'd189: ASCII_code_write <= "u";
                14'd190: ASCII_code_write <= "r";
                14'd191: ASCII_code_write <= "n";
                // default case handles space here
                14'd193: ASCII_code_write <= "t";
                14'd194: ASCII_code_write <= "o";
                // default case handles space here
                14'd196: ASCII_code_write <= "t";
                14'd197: ASCII_code_write <= "h";
                14'd198: ASCII_code_write <= "e";
                // default case handles space here
                14'd200: ASCII_code_write <= "m";
                14'd201: ASCII_code_write <= "e";
                14'd202: ASCII_code_write <= "n";
                14'd203: ASCII_code_write <= "u";
                // default case handles space here
                14'd205: ASCII_code_write <= "p";
                14'd206: ASCII_code_write <= "r";
                14'd207: ASCII_code_write <= "e";
                14'd208: ASCII_code_write <= "s";
                14'd209: ASCII_code_write <= "s";
                // default case handles space here
                14'd211: ASCII_code_write <= "t";
                14'd212: ASCII_code_write <= "h";
                14'd213: ASCII_code_write <= "e";
                // default case handles space here
                14'd215: ASCII_code_write <= "E";
                14'd216: ASCII_code_write <= "s";
                14'd217: ASCII_code_write <= "c";
                // default case handles space here
                14'd219: ASCII_code_write <= "k";
                14'd220: ASCII_code_write <= "e";
                14'd221: ASCII_code_write <= "y";
                14'd222: ASCII_code_write <= ".";
                14'd223: ASCII_code_write <= ".";
                14'd224: ASCII_code_write <= ".";
                14'd225: ASCII_code_write <= ")";
                
                14'd2433: ASCII_code_write <= "1";
                14'd2434: ASCII_code_write <= ":";
                // default case handles space here
                14'd2436: ASCII_code_write <= "E";
                14'd2437: ASCII_code_write <= "d";
                14'd2438: ASCII_code_write <= "i";
                14'd2439: ASCII_code_write <= "t";
                // default case handles space here
                14'd2441: ASCII_code_write <= "S";
                14'd2442: ASCII_code_write <= "o";
                14'd2443: ASCII_code_write <= "u";
                14'd2444: ASCII_code_write <= "r";
                14'd2445: ASCII_code_write <= "c";
                14'd2446: ASCII_code_write <= "e";
                        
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
                        
                    else if (cursor_row > 0) begin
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
                
                else if (ASCII_char == 8'h09) begin
                    write_en <= 1'b0;
                    
                    // ASCII 0x09 = TAB
                    if (cursor_col < CHARS_NUM - 4) begin
                        cursor_col <= cursor_col + 4;
                        cursor_row <= cursor_row;
                    end
                    
                    else if (cursor_row < LINES_NUM - 1)begin
                        /*
                            Initially I had TAB do nothing as
                            the cursor approached the screen
                            edge, but that doesn't really make
                            any sense, so now it just functions
                            like enter would (in this case only)
                        */
                        cursor_row <= cursor_row + 1;
                        cursor_col <= 0;
                    end
                end
                
                /*
                    Arrow Keys
                    
                    E0 bytes are ignored as none of the
                    scancodes collide with the other
                    supported scancodes/ASCII characters
                    
                    The implementations are similar to
                    BACKSPACE and ENTER with the difference
                    begin that the arrow keys do not
                    overwrite the screen content
                */
                
                // Left arrow key
                else if (ASCII_char == 8'h81) begin
                    write_en <= 1'b0;
                    
                    if (cursor_col > 0) begin
                        cursor_col <= cursor_col - 1;
                        cursor_row <= cursor_row;
                    end
                        
                    else if (cursor_row > 0) begin
                        cursor_row <= cursor_row - 1;
                        cursor_col <= CHARS_NUM - 1;
                    end
                end
                
                // Up arrow key
                else if (ASCII_char == 8'h8D) begin
                    write_en <= 1'b0;
                    
                    if (cursor_row > 0) begin
                        cursor_col <= cursor_col;
                        cursor_row <= cursor_row - 1;
                    end
                end
                
                // Down arrow key
                else if (ASCII_char == 8'h90) begin
                    write_en <= 1'b0;
                    
                    if (cursor_row < LINES_NUM - 1) begin
                        cursor_col <= cursor_col;
                        cursor_row <= cursor_row + 1;
                    end
                end
                
                // Right arrow key
                else if (ASCII_char == 8'h9D) begin
                    write_en <= 1'b0;
                    
                    if (cursor_col < CHARS_NUM - 1) begin
                        cursor_col <= cursor_col + 1;
                        cursor_row <= cursor_row;
                    end
                    
                    else if (cursor_row < LINES_NUM - 1) begin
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
                            
                    else if (cursor_row < LINES_NUM - 1) begin
                        // Increment cursor to start of new line
                        cursor_col <= 0;
                        cursor_row <= cursor_row + 1;
                    end
                end
            end
        end
    end
    
    // Viewport Sliding Window (Sequential) Logic
    always @(posedge clk25MHz) begin
        if (reset || next_state != state) begin
            viewport_scroll_top_row <= 0;
        end
        
        else if (cursor_row < viewport_scroll_top_row) begin
            viewport_scroll_top_row <= cursor_row;
        end
        
        else if (cursor_row > viewport_scroll_top_row + NUM_VIEWPORT_LINES) begin
            viewport_scroll_top_row <= cursor_row - NUM_VIEWPORT_LINES;
        end
    end
    
    // Adding external state visibility (for a mux bus implementation)
    assign display_state = state;
    
    // Cursor glyph coordinate outputs
    assign glyph_pix_row = cursor_row - viewport_scroll_top_row;
    assign glyph_pix_col = cursor_col;
    
endmodule
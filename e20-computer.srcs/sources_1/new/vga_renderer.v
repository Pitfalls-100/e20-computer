`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls-100
// 
// Create Date: 11/15/2026 02:48:45 PM
// Design Name: 
// Module Name: vga_renderer
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A VGA text render that relies on the VGA synchronization and ROM
//              submodules to display text in the viewport of an ACER Monitor
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Pitfalls-100
// 
// Create Date: 11/15/2026 02:48:45 PM
// Design Name: 
// Module Name: vga_renderer
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A VGA text render that relies on the VGA synchronization and ROM
//              submodules to display text in the viewport of an ACER Monitor
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module vga_renderer(
    input          clk25MHz,
    input          reset,
    // VGA sync inputs
    input  [9:0]   pixel_x, pixel_y,
    input          video_on, hsync, vsync,
    // Character buffer read data (used ONLY in SOURCE state)
    input  [7:0]   char_data,
    // Display state & assembler status inputs
    input          asm_busy,
    input  [2:0]   display_state,
    input          lat_err_lex,
    input          lat_err_syntax,
    input          lat_err_symbol,
    input  [12:0]  lat_word_count,
    // HEXDUMP read port connected to display_fsm's dump_mem
    output [6:0]   dump_rd_addr,
    input  [15:0]  dump_rd_data,
    // CPU trace read port connected to display_fsm's trace_mem
    output [6:0]   trace_rd_addr,
    input  [152:0] trace_rd_data,
    input  [6:0]   trace_count,
    // Optional color override
    input  [11:0]  text_color_override,
    input          use_color_override,
    // Cursor inputs
    input  [6:0]   cursor_col,
    input  [6:0]   cursor_row,
    input          cursor_en,
    input  [6:0]   viewport_scroll_top_row,
    // Outputs
    output [13:0]  char_addr,
    output [3:0]   vga_red, vga_green, vga_blue,
    output         hsync_out, vsync_out
    );

    localparam BOOTUP  = 3'd0;
    localparam START   = 3'd1;
    localparam MENU    = 3'd2;
    localparam SOURCE  = 3'd3;
    localparam ASM     = 3'd4;
    localparam HEXDUMP = 3'd5;
    localparam CPU     = 3'd6;

    function [7:0] hex_to_ascii(input [3:0] nibble);
        hex_to_ascii = (nibble < 4'd10) ? ("0" + nibble) : ("A" + (nibble - 4'd10));
    endfunction

    wire [6:0] col     = pixel_x[9:3];
    wire [2:0] glyph_x = pixel_x[2:0];
    wire [6:0] row     = pixel_y[9:3];
    wire [2:0] glyph_y = pixel_y[2:0];

    // Linear address for char_bufr (used when display_state == SOURCE)
    wire [6:0]  bufr_row   = row + viewport_scroll_top_row;
    wire [13:0] screen_idx = (row << 6) + (row << 4) + col; // row * 80 + col
    assign char_addr = (bufr_row << 6) + (bufr_row << 4) + col;

    // Drive dump_mem read address directly from centered VGA row/col
    // Data starts at Row 23, Col 17 (45 chars wide -> Cols 17..61)
    wire [12:0] hd_base_addr = (row - 7'd23) << 3;
    wire [2:0]  hd_word_idx  = (col - 7'd23) / 5;
    wire [2:0]  hd_char_idx  = (col - 7'd23) % 5;
    assign dump_rd_addr      = hd_base_addr[6:0] + {4'b0000, hd_word_idx};

    // Drive trace_mem read address directly from VGA row (Row 0 = header, Rows 1..59 = data)
    assign trace_rd_addr = (row > 7'd0) ? (row - 7'd1) : 7'd0;

    // Unpack 153-bit trace entry:
    // {pc[12:0], r7..r0[127:0], func_alu[2:0], mux_alu, mux_pc[1:0], mux_rf, mux_tgt[1:0], mux_dst[1:0], we_rf}
    wire [15:0] tr_pc = {3'b000, trace_rd_data[152:140]};
    wire [15:0] tr_r0 = trace_rd_data[27:12];
    wire [15:0] tr_r1 = trace_rd_data[43:28];
    wire [15:0] tr_r2 = trace_rd_data[59:44];
    wire [15:0] tr_r3 = trace_rd_data[75:60];
    wire [15:0] tr_r4 = trace_rd_data[91:76];
    wire [15:0] tr_r5 = trace_rd_data[107:92];
    wire [15:0] tr_r6 = trace_rd_data[123:108];
    wire [15:0] tr_r7 = trace_rd_data[139:124];
    wire [2:0]  tr_fa = trace_rd_data[11:9];
    wire        tr_ma = trace_rd_data[8];
    wire [1:0]  tr_mp = trace_rd_data[7:6];
    wire        tr_mr = trace_rd_data[5];
    wire [1:0]  tr_mt = trace_rd_data[4:3];
    wire [1:0]  tr_md = trace_rd_data[2:1];
    wire        tr_wr = trace_rd_data[0];
    wire        tr_wd = 1'b0;

    // Combinational UI character generator for all non-SOURCE states
    reg [7:0] ui_char;
    always @(*) begin
        ui_char = " ";
        case (display_state)
            BOOTUP: begin
                case (screen_idx)
                    14'd1959: ui_char = "A";
                    14'd1960: ui_char = "n";

                    // Custom NYU | TANDON Lockup Tile Glyphs
                    14'd2182: ui_char = 8'h80;
                    14'd2183: ui_char = 8'h81;
                    14'd2184: ui_char = 8'h81;
                    14'd2185: ui_char = 8'h81;
                    14'd2186: ui_char = 8'h81;
                    14'd2187: ui_char = 8'h82;
                    14'd2198: ui_char = 8'h83;
                    14'd2262: ui_char = 8'h84;
                    14'd2263: ui_char = 8'h85;
                    14'd2264: ui_char = 8'h86;
                    14'd2265: ui_char = 8'h87;
                    14'd2266: ui_char = 8'h81;
                    14'd2267: ui_char = 8'h82;
                    14'd2268: ui_char = 8'h88;
                    14'd2269: ui_char = 8'h89;
                    14'd2270: ui_char = 8'h8A;
                    14'd2271: ui_char = 8'h8B;
                    14'd2272: ui_char = 8'h8C;
                    14'd2273: ui_char = 8'h8D;
                    14'd2274: ui_char = 8'h8A;
                    14'd2276: ui_char = 8'h8E;
                    14'd2278: ui_char = 8'h82;
                    14'd2279: ui_char = 8'h8F;
                    14'd2280: ui_char = 8'h90;
                    14'd2281: ui_char = 8'h91;
                    14'd2282: ui_char = 8'h92;
                    14'd2283: ui_char = 8'h93;
                    14'd2284: ui_char = 8'h94;
                    14'd2285: ui_char = 8'h95;
                    14'd2286: ui_char = 8'h96;
                    14'd2287: ui_char = 8'h97;
                    14'd2288: ui_char = 8'h98;
                    14'd2289: ui_char = 8'h99;
                    14'd2290: ui_char = 8'h9A;
                    14'd2291: ui_char = 8'h9B;
                    14'd2292: ui_char = 8'h9C;
                    14'd2293: ui_char = 8'h9D;
                    14'd2294: ui_char = 8'h9E;
                    14'd2295: ui_char = 8'h9F;
                    14'd2296: ui_char = 8'hA0;
                    14'd2342: ui_char = 8'h84;
                    14'd2343: ui_char = 8'hA1;
                    14'd2344: ui_char = 8'hA2;
                    14'd2345: ui_char = 8'hA3;
                    14'd2346: ui_char = 8'h81;
                    14'd2347: ui_char = 8'h82;
                    14'd2348: ui_char = 8'hA4;
                    14'd2349: ui_char = 8'hA5;
                    14'd2350: ui_char = 8'hA6;
                    14'd2351: ui_char = 8'hA7;
                    14'd2352: ui_char = 8'hA8;
                    14'd2353: ui_char = 8'hA9;
                    14'd2354: ui_char = 8'hAA;
                    14'd2356: ui_char = 8'hAB;
                    14'd2358: ui_char = 8'h82;
                    14'd2360: ui_char = 8'hA4;
                    14'd2362: ui_char = 8'hAC;
                    14'd2363: ui_char = 8'hAD;
                    14'd2364: ui_char = 8'hAE;
                    14'd2365: ui_char = 8'hAF;
                    14'd2366: ui_char = 8'hB0;
                    14'd2367: ui_char = 8'hB1;
                    14'd2368: ui_char = 8'hB2;
                    14'd2369: ui_char = 8'hB3;
                    14'd2370: ui_char = 8'hB4;
                    14'd2371: ui_char = 8'hB5;
                    14'd2373: ui_char = 8'hB6;
                    14'd2374: ui_char = 8'hA4;
                    14'd2375: ui_char = 8'hB7;
                    14'd2376: ui_char = 8'hB8;
                    14'd2422: ui_char = 8'h84;
                    14'd2423: ui_char = 8'h81;
                    14'd2424: ui_char = 8'hB9;
                    14'd2425: ui_char = 8'h81;
                    14'd2426: ui_char = 8'h81;
                    14'd2427: ui_char = 8'h82;
                    14'd2428: ui_char = 8'hA4;
                    14'd2429: ui_char = 8'hBA;
                    14'd2430: ui_char = 8'hBB;
                    14'd2432: ui_char = 8'hAA;
                    14'd2434: ui_char = 8'hBC;
                    14'd2435: ui_char = 8'hBD;
                    14'd2436: ui_char = 8'hBE;
                    14'd2438: ui_char = 8'h82;
                    14'd2440: ui_char = 8'hA4;
                    14'd2441: ui_char = 8'hBF;
                    14'd2442: ui_char = 8'hC0;
                    14'd2443: ui_char = 8'hC1;
                    14'd2444: ui_char = 8'hC2;
                    14'd2445: ui_char = 8'hC3;
                    14'd2446: ui_char = 8'hC4;
                    14'd2447: ui_char = 8'hB1;
                    14'd2448: ui_char = 8'hC5;
                    14'd2449: ui_char = 8'hC6;
                    14'd2450: ui_char = 8'hC7;
                    14'd2451: ui_char = 8'hC8;
                    14'd2452: ui_char = 8'hC9;
                    14'd2453: ui_char = 8'hCA;
                    14'd2454: ui_char = 8'hA4;
                    14'd2455: ui_char = 8'hCB;
                    14'd2456: ui_char = 8'hCC;
                    14'd2502: ui_char = 8'h84;
                    14'd2503: ui_char = 8'h81;
                    14'd2504: ui_char = 8'hCD;
                    14'd2505: ui_char = 8'h81;
                    14'd2506: ui_char = 8'h81;
                    14'd2507: ui_char = 8'h82;
                    14'd2518: ui_char = 8'h82;

                    14'd2752: ui_char = "C";
                    14'd2753: ui_char = "o";
                    14'd2754: ui_char = "m";
                    14'd2755: ui_char = "p";
                    14'd2756: ui_char = "u";
                    14'd2757: ui_char = "t";
                    14'd2758: ui_char = "e";
                    14'd2759: ui_char = "r";
                    14'd2761: ui_char = "S";
                    14'd2762: ui_char = "y";
                    14'd2763: ui_char = "s";
                    14'd2764: ui_char = "t";
                    14'd2765: ui_char = "e";
                    14'd2766: ui_char = "m";

                    default:  ui_char = " ";
                endcase
            end

            START: begin
                case (screen_idx)
                    14'd2266: ui_char = "W";
                    14'd2267: ui_char = "e";
                    14'd2268: ui_char = "l";
                    14'd2269: ui_char = "c";
                    14'd2270: ui_char = "o";
                    14'd2271: ui_char = "m";
                    14'd2272: ui_char = "e";
                    // default case handles space here
                    14'd2274: ui_char = "t";
                    14'd2275: ui_char = "o";
                    // default case handles space here
                    14'd2277: ui_char = "t";
                    14'd2278: ui_char = "h";
                    14'd2279: ui_char = "e";
                    // default case handles space here
                    14'd2281: ui_char = "E";
                    14'd2282: ui_char = "2";
                    14'd2283: ui_char = "0";
                    // default case handles space here
                    14'd2285: ui_char = "C";
                    14'd2286: ui_char = "o";
                    14'd2287: ui_char = "m";
                    14'd2288: ui_char = "p";
                    14'd2289: ui_char = "u";
                    14'd2290: ui_char = "t";
                    14'd2291: ui_char = "e";
                    14'd2292: ui_char = "r";
                    14'd2293: ui_char = "!";

                    default:  ui_char = " ";
                endcase
            end

            MENU: begin
                case (screen_idx)
                    14'd2:    ui_char = "H";
                    14'd3:    ui_char = "e";
                    14'd4:    ui_char = "l";
                    14'd5:    ui_char = "l";
                    14'd6:    ui_char = "o";
                    // default case handles space here
                    14'd8:    ui_char = "u";
                    14'd9:    ui_char = "s";
                    14'd10:   ui_char = "e";
                    14'd11:   ui_char = "r";
                    14'd12:   ui_char = ",";
                    // default case handles space here
                    14'd14:   ui_char = "t";
                    14'd15:   ui_char = "h";
                    14'd16:   ui_char = "e";
                    // default case handles space here
                    14'd18:   ui_char = "s";
                    14'd19:   ui_char = "o";
                    14'd20:   ui_char = "l";
                    14'd21:   ui_char = "e";
                    // default case handles space here
                    14'd23:   ui_char = "p";
                    14'd24:   ui_char = "u";
                    14'd25:   ui_char = "r";
                    14'd26:   ui_char = "p";
                    14'd27:   ui_char = "o";
                    14'd28:   ui_char = "s";
                    14'd29:   ui_char = "e";
                    // default case handles space here
                    14'd31:   ui_char = "o";
                    14'd32:   ui_char = "f";
                    // default case handles space here
                    14'd34:   ui_char = "t";
                    14'd35:   ui_char = "h";
                    14'd36:   ui_char = "i";
                    14'd37:   ui_char = "s";
                    // default case handles space here
                    14'd39:   ui_char = "c";
                    14'd40:   ui_char = "o";
                    14'd41:   ui_char = "m";
                    14'd42:   ui_char = "p";
                    14'd43:   ui_char = "u";
                    14'd44:   ui_char = "t";
                    14'd45:   ui_char = "e";
                    14'd46:   ui_char = "r";
                    // default case handles space here
                    14'd48:   ui_char = "i";
                    14'd49:   ui_char = "s";
                    // default case handles space here
                    14'd51:   ui_char = "t";
                    14'd52:   ui_char = "o";
                    // default case handles space here
                    14'd54:   ui_char = "e";
                    14'd55:   ui_char = "n";
                    14'd56:   ui_char = "c";
                    14'd57:   ui_char = "o";
                    14'd58:   ui_char = "d";
                    14'd59:   ui_char = "e";
                    // default case handles space here
                    14'd61:   ui_char = "a";
                    14'd62:   ui_char = "n";
                    14'd63:   ui_char = "d";
                    // default case handles space here
                    14'd65:   ui_char = "r";
                    14'd66:   ui_char = "u";
                    14'd67:   ui_char = "n";
                    // default case handles space here
                    14'd69:   ui_char = "v";
                    14'd70:   ui_char = "a";
                    14'd71:   ui_char = "l";
                    14'd72:   ui_char = "i";
                    14'd73:   ui_char = "d";
                    // default case handles space here
                    14'd75:   ui_char = "E";
                    14'd76:   ui_char = "2";
                    14'd77:   ui_char = "0";

                    14'd81:   ui_char = "a";
                    14'd82:   ui_char = "s";
                    14'd83:   ui_char = "s";
                    14'd84:   ui_char = "e";
                    14'd85:   ui_char = "m";
                    14'd86:   ui_char = "b";
                    14'd87:   ui_char = "l";
                    14'd88:   ui_char = "y";
                    // default case handles space here
                    14'd90:   ui_char = "i";
                    14'd91:   ui_char = "n";
                    14'd92:   ui_char = "s";
                    14'd93:   ui_char = "t";
                    14'd94:   ui_char = "r";
                    14'd95:   ui_char = "u";
                    14'd96:   ui_char = "c";
                    14'd97:   ui_char = "t";
                    14'd98:   ui_char = "i";
                    14'd99:   ui_char = "o";
                    14'd100:  ui_char = "n";
                    // default case handles space here
                    14'd102:  ui_char = "c";
                    14'd103:  ui_char = "o";
                    14'd104:  ui_char = "d";
                    14'd105:  ui_char = "e";
                    14'd106:  ui_char = ",";
                    // default case handles space here
                    14'd108:  ui_char = "u";
                    14'd109:  ui_char = "s";
                    14'd110:  ui_char = "e";
                    // default case handles space here
                    14'd112:  ui_char = "t";
                    14'd113:  ui_char = "h";
                    14'd114:  ui_char = "e";
                    // default case handles space here
                    14'd116:  ui_char = "n";
                    14'd117:  ui_char = "u";
                    14'd118:  ui_char = "m";
                    14'd119:  ui_char = "e";
                    14'd120:  ui_char = "r";
                    14'd121:  ui_char = "i";
                    14'd122:  ui_char = "c";
                    14'd123:  ui_char = "a";
                    14'd124:  ui_char = "l";
                    // default case handles space here
                    14'd126:  ui_char = "k";
                    14'd127:  ui_char = "e";
                    14'd128:  ui_char = "y";
                    14'd129:  ui_char = "s";
                    // default case handles space here
                    14'd131:  ui_char = "l";
                    14'd132:  ui_char = "i";
                    14'd133:  ui_char = "s";
                    14'd134:  ui_char = "t";
                    14'd135:  ui_char = "e";
                    14'd136:  ui_char = "d";
                    // default case handles space here
                    14'd138:  ui_char = "b";
                    14'd139:  ui_char = "e";
                    14'd140:  ui_char = "l";
                    14'd141:  ui_char = "o";
                    14'd142:  ui_char = "w";
                    // default case handles space here
                    14'd144:  ui_char = "t";
                    14'd145:  ui_char = "o";
                    // default case handles space here
                    14'd147:  ui_char = "n";
                    14'd148:  ui_char = "a";
                    14'd149:  ui_char = "v";
                    14'd150:  ui_char = "i";
                    14'd151:  ui_char = "g";
                    14'd152:  ui_char = "a";
                    14'd153:  ui_char = "t";
                    14'd154:  ui_char = "e";
                    // default case handles space here
                    14'd156:  ui_char = "t";
                    14'd157:  ui_char = "h";
                    14'd158:  ui_char = "e";

                    14'd173:  ui_char = "c";
                    14'd174:  ui_char = "o";
                    14'd175:  ui_char = "m";
                    14'd176:  ui_char = "p";
                    14'd177:  ui_char = "u";
                    14'd178:  ui_char = "t";
                    14'd179:  ui_char = "e";
                    14'd180:  ui_char = "r";
                    // default case handles space here
                    14'd182:  ui_char = "(";
                    14'd183:  ui_char = "t";
                    14'd184:  ui_char = "o";
                    // default case handles space here
                    14'd186:  ui_char = "r";
                    14'd187:  ui_char = "e";
                    14'd188:  ui_char = "t";
                    14'd189:  ui_char = "u";
                    14'd190:  ui_char = "r";
                    14'd191:  ui_char = "n";
                    // default case handles space here
                    14'd193:  ui_char = "t";
                    14'd194:  ui_char = "o";
                    // default case handles space here
                    14'd196:  ui_char = "t";
                    14'd197:  ui_char = "h";
                    14'd198:  ui_char = "e";
                    // default case handles space here
                    14'd200:  ui_char = "m";
                    14'd201:  ui_char = "e";
                    14'd202:  ui_char = "n";
                    14'd203:  ui_char = "u";
                    // default case handles space here
                    14'd205:  ui_char = "p";
                    14'd206:  ui_char = "r";
                    14'd207:  ui_char = "e";
                    14'd208:  ui_char = "s";
                    14'd209:  ui_char = "s";
                    // default case handles space here
                    14'd211:  ui_char = "t";
                    14'd212:  ui_char = "h";
                    14'd213:  ui_char = "e";
                    // default case handles space here
                    14'd215:  ui_char = "E";
                    14'd216:  ui_char = "s";
                    14'd217:  ui_char = "c";
                    // default case handles space here
                    14'd219:  ui_char = "k";
                    14'd220:  ui_char = "e";
                    14'd221:  ui_char = "y";
                    14'd222:  ui_char = ".";
                    14'd223:  ui_char = ".";
                    14'd224:  ui_char = ".";
                    14'd225:  ui_char = ")";

                    14'd2433: ui_char = "1";
                    14'd2434: ui_char = ":";
                    // default case handles space here
                    14'd2436: ui_char = "E";
                    14'd2437: ui_char = "d";
                    14'd2438: ui_char = "i";
                    14'd2439: ui_char = "t";
                    // default case handles space here
                    14'd2441: ui_char = "S";
                    14'd2442: ui_char = "o";
                    14'd2443: ui_char = "u";
                    14'd2444: ui_char = "r";
                    14'd2445: ui_char = "c";
                    14'd2446: ui_char = "e";

                    14'd2511: ui_char = "2";
                    14'd2512: ui_char = ":";
                    // default case handles space here
                    14'd2514: ui_char = "A";
                    14'd2515: ui_char = "s";
                    14'd2516: ui_char = "s";
                    14'd2517: ui_char = "e";
                    14'd2518: ui_char = "m";
                    14'd2519: ui_char = "b";
                    14'd2520: ui_char = "l";
                    14'd2521: ui_char = "e";
                    // default case handles space here
                    14'd2523: ui_char = "S";
                    14'd2524: ui_char = "o";
                    14'd2525: ui_char = "u";
                    14'd2526: ui_char = "r";
                    14'd2527: ui_char = "c";
                    14'd2528: ui_char = "e";

                    14'd2593: ui_char = "3";
                    14'd2594: ui_char = ":";
                    // default case handles space here
                    14'd2596: ui_char = "R";
                    14'd2597: ui_char = "u";
                    14'd2598: ui_char = "n";
                    // default case handles space here
                    14'd2600: ui_char = "S";
                    14'd2601: ui_char = "o";
                    14'd2602: ui_char = "u";
                    14'd2603: ui_char = "r";
                    14'd2604: ui_char = "c";
                    14'd2605: ui_char = "e";

                    default:  ui_char = " ";
                endcase
            end

            ASM: begin
                if (asm_busy) begin
                    if (row == 7'd29) begin
                        case (col)
                            7'd33:   ui_char = "A";
                            7'd34:   ui_char = "s";
                            7'd35:   ui_char = "s";
                            7'd36:   ui_char = "e";
                            7'd37:   ui_char = "m";
                            7'd38:   ui_char = "b";
                            7'd39:   ui_char = "l";
                            7'd40:   ui_char = "i";
                            7'd41:   ui_char = "n";
                            7'd42:   ui_char = "g";
                            7'd43:   ui_char = ".";
                            7'd44:   ui_char = ".";
                            7'd45:   ui_char = ".";
                            
                            default: ui_char = " ";
                        endcase
                    end
                end
                
                else begin
                    if (row == 7'd29) begin
                        case (col)
                            7'd36:   ui_char = (lat_err_lex || lat_err_syntax || lat_err_symbol) ? "E" : "A";
                            7'd37:   ui_char = (lat_err_lex || lat_err_syntax || lat_err_symbol) ? "R" : "S";
                            7'd38:   ui_char = (lat_err_lex || lat_err_syntax || lat_err_symbol) ? "R" : "M";
                            7'd39:   ui_char = " ";
                            7'd40:   ui_char = lat_err_lex    ? "L" :
                                               lat_err_syntax ? "S" :
                                               lat_err_symbol ? "S" : "O";
                            7'd41:   ui_char = lat_err_lex    ? "E" :
                                               lat_err_syntax ? "Y" :
                                               lat_err_symbol ? "Y" : "K";
                            7'd42:   ui_char = lat_err_lex    ? "X" :
                                               lat_err_syntax ? "N" :
                                               lat_err_symbol ? "M" : " ";
                            default: ui_char = " ";
                        endcase
                    end
                end
            end

            HEXDUMP: begin
                if (row == 7'd21) begin
                    case (col)
                        7'd33:   ui_char = "W";
                        7'd34:   ui_char = "O";
                        7'd35:   ui_char = "R";
                        7'd36:   ui_char = "D";
                        7'd37:   ui_char = "S";
                        7'd38:   ui_char = ":";
                        // default case handles space here
                        7'd40:   ui_char = "0";
                        7'd41:   ui_char = "x";
                        7'd42:   ui_char = hex_to_ascii({3'b000, lat_word_count[12]});
                        7'd43:   ui_char = hex_to_ascii(lat_word_count[11:8]);
                        7'd44:   ui_char = hex_to_ascii(lat_word_count[7:4]);
                        7'd45:   ui_char = hex_to_ascii(lat_word_count[3:0]);
                        default: ui_char = " ";
                    endcase
                end
                
                else if (row >= 7'd23 && hd_base_addr < lat_word_count && hd_base_addr < 13'd128) begin
                    if (col >= 7'd17 && col < 7'd21) begin
                        case (col)
                            7'd17:   ui_char = hex_to_ascii({3'b000, hd_base_addr[12]});
                            7'd18:   ui_char = hex_to_ascii(hd_base_addr[11:8]);
                            7'd19:   ui_char = hex_to_ascii(hd_base_addr[7:4]);
                            7'd20:   ui_char = hex_to_ascii(hd_base_addr[3:0]);
                            default: ui_char = " ";
                        endcase
                    end
                    
                    else if (col == 7'd21) begin
                        ui_char = ":";
                    end
                    
                    else if (col >= 7'd23 && col < 7'd63 &&
                                 (hd_base_addr + {10'd0, hd_word_idx}) < lat_word_count &&
                                 hd_char_idx < 3'd4) begin
                        case (hd_char_idx)
                            3'd0:    ui_char = hex_to_ascii(dump_rd_data[15:12]);
                            3'd1:    ui_char = hex_to_ascii(dump_rd_data[11:8]);
                            3'd2:    ui_char = hex_to_ascii(dump_rd_data[7:4]);
                            3'd3:    ui_char = hex_to_ascii(dump_rd_data[3:0]);
                            default: ui_char = " ";
                        endcase
                    end else begin
                        ui_char = " ";
                    end
                end else begin
                    ui_char = " ";
                end
            end

            CPU: begin
                if (row == 7'd0) begin
                    // Header row (cols 0..79)
                    case (col)
                        7'd1:  ui_char = "P"; 7'd2:  ui_char = "C";
                        // default case handles spaces here
                        7'd6:  ui_char = "$"; 7'd7:  ui_char = "0";
                        // default case handles spaces here
                        7'd11: ui_char = "$"; 7'd12: ui_char = "1";
                        // default case handles spaces here
                        7'd16: ui_char = "$"; 7'd17: ui_char = "2";
                        // default case handles spaces here
                        7'd21: ui_char = "$"; 7'd22: ui_char = "3";
                        // default case handles spaces here
                        7'd26: ui_char = "$"; 7'd27: ui_char = "4";
                        // default case handles spaces here
                        7'd31: ui_char = "$"; 7'd32: ui_char = "5";
                        // default case handles spaces here
                        7'd36: ui_char = "$"; 7'd37: ui_char = "6";
                        // default case handles spaces here
                        7'd41: ui_char = "$"; 7'd42: ui_char = "7";
                        // default case handles spaces here
                        7'd45: ui_char = "F"; 7'd46: ui_char = "A"; // funcALU
                        // default case handles spaces here
                        7'd49: ui_char = "M"; 7'd50: ui_char = "A"; // muxALU
                        // default case handles spaces here
                        7'd53: ui_char = "M"; 7'd54: ui_char = "P"; // muxPC
                        // default case handles spaces here
                        7'd57: ui_char = "M"; 7'd58: ui_char = "R"; // muxRF
                        // default case handles spaces here
                        7'd61: ui_char = "M"; 7'd62: ui_char = "T"; // muxTGT
                        // default case handles spaces here
                        7'd65: ui_char = "M"; 7'd66: ui_char = "D"; // muxDST
                        // default case handles spaces here
                        7'd69: ui_char = "W"; 7'd70: ui_char = "R"; // weRF
                        // default case handles spaces here
                        7'd73: ui_char = "W"; 7'd74: ui_char = "D"; // weDMEM
                        
                        default: ui_char = " ";
                    endcase
                end
                
                else if ((row - 7'd1) < trace_count && row <= 7'd59) begin
                    case (col)
                        // PC
                        7'd0:  ui_char = hex_to_ascii(tr_pc[15:12]);
                        7'd1:  ui_char = hex_to_ascii(tr_pc[11:8]);
                        7'd2:  ui_char = hex_to_ascii(tr_pc[7:4]);
                        7'd3:  ui_char = hex_to_ascii(tr_pc[3:0]);
                        
                        // default case handles space here
                        
                        // $0 
                        7'd5:  ui_char = hex_to_ascii(tr_r0[15:12]);
                        7'd6:  ui_char = hex_to_ascii(tr_r0[11:8]);
                        7'd7:  ui_char = hex_to_ascii(tr_r0[7:4]);
                        7'd8:  ui_char = hex_to_ascii(tr_r0[3:0]);
                        
                        // default case handles space here
                        
                        // $1
                        7'd10: ui_char = hex_to_ascii(tr_r1[15:12]);
                        7'd11: ui_char = hex_to_ascii(tr_r1[11:8]);
                        7'd12: ui_char = hex_to_ascii(tr_r1[7:4]);
                        7'd13: ui_char = hex_to_ascii(tr_r1[3:0]);
                        
                        // default case handles space here
                        
                        // $2
                        7'd15: ui_char = hex_to_ascii(tr_r2[15:12]);
                        7'd16: ui_char = hex_to_ascii(tr_r2[11:8]);
                        7'd17: ui_char = hex_to_ascii(tr_r2[7:4]);
                        7'd18: ui_char = hex_to_ascii(tr_r2[3:0]);
                        
                        // default case handles space here
                        
                        // $3
                        7'd20: ui_char = hex_to_ascii(tr_r3[15:12]);
                        7'd21: ui_char = hex_to_ascii(tr_r3[11:8]);
                        7'd22: ui_char = hex_to_ascii(tr_r3[7:4]);
                        7'd23: ui_char = hex_to_ascii(tr_r3[3:0]);
                        
                        // default case handles space here
                        
                        // $4
                        7'd25: ui_char = hex_to_ascii(tr_r4[15:12]);
                        7'd26: ui_char = hex_to_ascii(tr_r4[11:8]);
                        7'd27: ui_char = hex_to_ascii(tr_r4[7:4]);
                        7'd28: ui_char = hex_to_ascii(tr_r4[3:0]);
                        
                        // default case handles space here
                        
                        // $5
                        7'd30: ui_char = hex_to_ascii(tr_r5[15:12]);
                        7'd31: ui_char = hex_to_ascii(tr_r5[11:8]);
                        7'd32: ui_char = hex_to_ascii(tr_r5[7:4]);
                        7'd33: ui_char = hex_to_ascii(tr_r5[3:0]);
                        
                        // default case handles space here
                        
                        // $6
                        7'd35: ui_char = hex_to_ascii(tr_r6[15:12]);
                        7'd36: ui_char = hex_to_ascii(tr_r6[11:8]);
                        7'd37: ui_char = hex_to_ascii(tr_r6[7:4]);
                        7'd38: ui_char = hex_to_ascii(tr_r6[3:0]);
                        
                        // default case handles space here
                        
                        // $7
                        7'd40: ui_char = hex_to_ascii(tr_r7[15:12]);
                        7'd41: ui_char = hex_to_ascii(tr_r7[11:8]);
                        7'd42: ui_char = hex_to_ascii(tr_r7[7:4]);
                        7'd43: ui_char = hex_to_ascii(tr_r7[3:0]);
                        
                        // default case handles space here
                        
                        // Control signals
                        7'd46: ui_char = hex_to_ascii({1'b0, tr_fa});
                        7'd50: ui_char = hex_to_ascii({3'b000, tr_ma});
                        7'd54: ui_char = hex_to_ascii({2'b00, tr_mp});
                        7'd58: ui_char = hex_to_ascii({3'b000, tr_mr});
                        7'd62: ui_char = hex_to_ascii({2'b00, tr_mt});
                        7'd66: ui_char = hex_to_ascii({2'b00, tr_md});
                        7'd70: ui_char = hex_to_ascii({3'b000, tr_wr});
                        7'd74: ui_char = hex_to_ascii({3'b000, tr_wd});
                        
                        default: ui_char = " ";
                    endcase
                end
                
                else begin
                    ui_char = " ";
                end
            end

            default: ui_char = " ";
        endcase
    end

    // Register ui_char by 1 cycle to match char_bufr's 1-cycle BRAM read latency
    reg [7:0] ui_char_reg;
    always @(posedge clk25MHz) begin
        if (reset)
            ui_char_reg <= " ";
        else
            ui_char_reg <= ui_char;
    end

    // Use char_bufr ONLY in SOURCE; all other frames use the registered UI overlay
    wire [7:0] effective_char = (display_state == SOURCE) ? char_data : ui_char_reg;

    // Delay pipeline to match BRAM / font_rom timing
    reg [1:0] delay_video, delay_hsync, delay_vsync;
    reg [2:0] glyph_x_delay_1, glyph_x_delay_2;
    reg [2:0] glyph_y_delay;
    reg [6:0] row_delay_1, row_delay_2;
    reg [6:0] col_delay_1, col_delay_2;
    reg       is_custom_tile_delay;

    always @(posedge clk25MHz) begin
        if (reset) begin
            delay_video          <= 2'b00;
            delay_hsync          <= 2'b11;
            delay_vsync          <= 2'b11;
            glyph_x_delay_1      <= 0;
            glyph_y_delay        <= 0;
            row_delay_1          <= 0;
            col_delay_1          <= 0;
            glyph_x_delay_2      <= 0;
            row_delay_2          <= 0;
            col_delay_2          <= 0;
            is_custom_tile_delay <= 1'b0;
        end else begin
            delay_video          <= { delay_video[0], video_on };
            delay_hsync          <= { delay_hsync[0], hsync };
            delay_vsync          <= { delay_vsync[0], vsync };
            glyph_x_delay_1      <= glyph_x;
            glyph_x_delay_2      <= glyph_x_delay_1;
            glyph_y_delay        <= glyph_y;
            row_delay_1          <= row;
            row_delay_2          <= row_delay_1;
            col_delay_1          <= col;
            col_delay_2          <= col_delay_1;
            is_custom_tile_delay <= effective_char[7];
        end
    end

    wire [7:0] row_data;
    font_rom e20_font (
        .clk       (clk25MHz),
        .asciiCode (effective_char),
        .charRow   (glyph_y_delay),
        .rowData   (row_data)
    );

    wire glyph_bit    = row_data[~glyph_x_delay_2];
    wire cursor_match = cursor_en && (col_delay_2 == cursor_col) && (row_delay_2 == cursor_row);
    wire pixel_on     = glyph_bit ^ cursor_match;

    reg [11:0] active_fg_color;
    always @(*) begin
        if (display_state == BOOTUP && is_custom_tile_delay)
            active_fg_color = 12'hFFF;
        else if (display_state == ASM && !asm_busy)
            active_fg_color = (lat_err_lex || lat_err_syntax || lat_err_symbol) ? 12'hF00 : 12'hFFF;
        else if (use_color_override)
            active_fg_color = text_color_override;
        else
            active_fg_color = 12'h0F0;
    end

    assign { vga_red, vga_green, vga_blue } = (delay_video[1] && pixel_on) ? active_fg_color : 12'h000;
    assign hsync_out = delay_hsync[1];
    assign vsync_out = delay_vsync[1];

endmodule
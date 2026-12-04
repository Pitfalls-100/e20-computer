`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: Piftalls100
// 
// Create Date: 12/03/2026 12:22:33 PM
// Design Name: 
// Module Name: scan_to_ascii
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A module that encodes PS/2 scancodes to an ASCII hexadecimal value
//              (hex is used to make indexing the font ROM easier)
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module scan_to_ascii(
    input clk25MHz,
    input reset,
    input rx_done_tick,
    input [7:0] scancode_in,
    output reg key_is_valid,
    output reg [7:0] scancode_out, ASCII_char
    );
    
    reg [7:0] ASCII_encoding;
    reg shift_held, f0_flag;
    
    // Sequential SHIFT scancode detection logic
    always @(posedge clk25MHz) begin
        key_is_valid <= 1'b0;
        
        if (reset) begin
            f0_flag <= 1'b0;
            shift_held <= 1'b0;
            key_is_valid <= 1'b0;
        end
        
        else if (rx_done_tick) begin
            if (scancode_in == 8'hF0) begin
                f0_flag <= 1'b1;
            end
            
            else if (f0_flag) begin
                f0_flag <= 1'b0;
                if (scancode_in == 8'h12) begin
                    shift_held <= 1'b0;
                end
            end
            
            // Yes, this computer supports the Left
            // Shift key only (on purpose of course)
            else if (scancode_in == 8'h12) begin
                shift_held <= 1'b1;
            end
            
            else if (scancode_in != 8'hE0 && ASCII_encoding != 8'h00) begin
                scancode_out <= scancode_in;
                ASCII_char <= ASCII_encoding;
                key_is_valid <= 1'b1;
            end
        end
    end
    
    // Combinational scancode encoding LUT
    always @(*) begin
        // SHIFT logic with encoding
        if (shift_held) begin
            case(scancode_in)
            8'h16: ASCII_encoding = 8'h21; // ! key
            8'h1E: ASCII_encoding = 8'h40; // @ key
            8'h26: ASCII_encoding = 8'h23; // # key
            8'h25: ASCII_encoding = 8'h24; // $ key
            8'h2E: ASCII_encoding = 8'h25; // % key
            8'h3D: ASCII_encoding = 8'h26; // & key
            8'h3E: ASCII_encoding = 8'h2a; // * key
            8'h46: ASCII_encoding = 8'h28; // ( key
            8'h45: ASCII_encoding = 8'h29; // ) key
            8'h55: ASCII_encoding = 8'h2b; // + key
            8'h15: ASCII_encoding = 8'h51; // Q key
            8'h1D: ASCII_encoding = 8'h57; // W key
            8'h24: ASCII_encoding = 8'h45; // E key
            8'h2D: ASCII_encoding = 8'h52; // R key
            8'h2C: ASCII_encoding = 8'h54; // T key
            8'h35: ASCII_encoding = 8'h59; // Y key
            8'h3C: ASCII_encoding = 8'h55; // U key
            8'h43: ASCII_encoding = 8'h49; // I key
            8'h44: ASCII_encoding = 8'h4f; // O key
            8'h4D: ASCII_encoding = 8'h50; // P key
            8'h1C: ASCII_encoding = 8'h41; // A key
            8'h1B: ASCII_encoding = 8'h53; // S key
            8'h23: ASCII_encoding = 8'h44; // D key
            8'h2B: ASCII_encoding = 8'h46; // F key
            8'h34: ASCII_encoding = 8'h47; // G key
            8'h33: ASCII_encoding = 8'h48; // H key
            8'h3B: ASCII_encoding = 8'h4a; // J key
            8'h42: ASCII_encoding = 8'h4b; // K key
            8'h4B: ASCII_encoding = 8'h4c; // L key
            8'h4C: ASCII_encoding = 8'h3a; // : key
            8'h52: ASCII_encoding = 8'h22; // " key
            8'h1A: ASCII_encoding = 8'h5a; // Z key
            8'h22: ASCII_encoding = 8'h58; // X key
            8'h21: ASCII_encoding = 8'h43; // C key
            8'h2A: ASCII_encoding = 8'h56; // V key
            8'h32: ASCII_encoding = 8'h42; // B key
            8'h31: ASCII_encoding = 8'h4e; // N key
            8'h3A: ASCII_encoding = 8'h4d; // M key
            8'h41: ASCII_encoding = 8'h3c; // < key
            8'h49: ASCII_encoding = 8'h3e; // > key
            8'h4A: ASCII_encoding = 8'h3f; // ? key
            default: ASCII_encoding = 8'h00; // Unsupported keys
            endcase
        end
        
        // Regular encoding
        else begin
            case(scancode_in)
            8'h76: ASCII_encoding = 8'h1B; // Esc key
            8'h16: ASCII_encoding = 8'h31; // 1 key
            8'h1E: ASCII_encoding = 8'h32; // 2 key
            8'h26: ASCII_encoding = 8'h33; // 3 key
            8'h25: ASCII_encoding = 8'h34; // 4 key
            8'h2E: ASCII_encoding = 8'h35; // 5 key
            8'h36: ASCII_encoding = 8'h36; // 6 key
            8'h3D: ASCII_encoding = 8'h37; // 7 key
            8'h3E: ASCII_encoding = 8'h38; // 8 key
            8'h46: ASCII_encoding = 8'h39; // 9 key
            8'h45: ASCII_encoding = 8'h30; // 0 key
            8'h4E: ASCII_encoding = 8'h2d; // - key
            8'h55: ASCII_encoding = 8'h3d; // = key
            8'h66: ASCII_encoding = 8'h08; // BACKSPACE key
            8'h0D: ASCII_encoding = 8'h09; // TAB key
            8'h15: ASCII_encoding = 8'h71; // q key
            8'h1D: ASCII_encoding = 8'h77; // w key
            8'h24: ASCII_encoding = 8'h65; // e key
            8'h2D: ASCII_encoding = 8'h72; // r key
            8'h2C: ASCII_encoding = 8'h74; // t key
            8'h35: ASCII_encoding = 8'h79; // y key
            8'h3C: ASCII_encoding = 8'h75; // u key
            8'h43: ASCII_encoding = 8'h69; // i key
            8'h44: ASCII_encoding = 8'h6f; // o key
            8'h4D: ASCII_encoding = 8'h70; // p key
            8'h1C: ASCII_encoding = 8'h61; // a key
            8'h1B: ASCII_encoding = 8'h73; // s key
            8'h23: ASCII_encoding = 8'h64; // d key
            8'h2B: ASCII_encoding = 8'h66; // f key
            8'h34: ASCII_encoding = 8'h67; // g key
            8'h33: ASCII_encoding = 8'h68; // h key
            8'h3B: ASCII_encoding = 8'h6a; // j key
            8'h42: ASCII_encoding = 8'h6b; // k key
            8'h4B: ASCII_encoding = 8'h6c; // l key
            8'h4C: ASCII_encoding = 8'h3b; // ; key
            8'h52: ASCII_encoding = 8'h27; // ' key
            8'h5A: ASCII_encoding = 8'h0d; // ENTER key
            8'h1A: ASCII_encoding = 8'h7a; // z key
            8'h22: ASCII_encoding = 8'h78; // x key
            8'h21: ASCII_encoding = 8'h63; // c key
            8'h2A: ASCII_encoding = 8'h76; // v key
            8'h32: ASCII_encoding = 8'h62; // b key
            8'h31: ASCII_encoding = 8'h6e; // n key
            8'h3A: ASCII_encoding = 8'h6d; // m key
            8'h41: ASCII_encoding = 8'h2c; // , key
            8'h49: ASCII_encoding = 8'h2e; // . key
            8'h4A: ASCII_encoding = 8'h2f; // / key
            8'h29: ASCII_encoding = 8'h20; // SPACE key
            8'h6B: ASCII_encoding = 8'h81; // Left arrow key
            8'h75: ASCII_encoding = 8'h8D; // Up arrow key
            8'h72: ASCII_encoding = 8'h90; // Down arrow key
            8'h74: ASCII_encoding = 8'h9D; // Right arrow key
            default: ASCII_encoding = 8'h00; // Unsupported keys
            endcase
        end
    end
    
endmodule

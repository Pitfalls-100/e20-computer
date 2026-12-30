`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 04:56:10 PM
// Design Name: 
// Module Name: resident_asm
// Project Name: e20-computer 
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A resident 2-pass absolute assembler for the E20 computer
//              that encodes valid E20 assembly instructions from the user's
//              data in the phase 1 datapath
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module resident_asm#(
    parameter BUFR_SIZE      = 9600,
    parameter BUFR_ADDR_W    = 14,
    parameter RAM_ADDR_W     = 13,
    parameter MAX_SYMBLS     = 32
)(
    input  wire                   clk25MHz,
    input  wire                   reset,
    // 1-cycle pulse to begin source program assembly
    input  wire                   start,
    
    // Read port to existing source character buffer BRAM
    output reg  [BUFR_ADDR_W-1:0] src_addr,
    input  wire [7:0]             src_char,
    
    // Write port to E20 dual-port instruction/data RAM
    output reg                    ram_we,
    output reg  [RAM_ADDR_W-1:0]  ram_addr,
    output reg  [15:0]            ram_wdata,
    
    // Status outputs (for display_fsm.v ASM frame)
    output reg                    busy,
    output reg                    done,
    output reg                    err_lex,
    output reg                    err_syntax,
    output reg                    err_symbol,
    output reg  [RAM_ADDR_W-1:0]  word_count
);

    /*
    
        Following the rather complex C++ reference, this module will
        implement the lexer and LL(1) parser as Moore FSMs (much like
        display_fsm.v)
    
    */
    
    // Static (fixed size) Symbol Table definition
    reg [47:0]           sym_key     [0:MAX_SYMBLS-1];
    reg [RAM_ADDR_W-1:0] sym_addr    [0:MAX_SYMBLS-1];
    reg                  sym_defined [0:MAX_SYMBLS-1];
    reg                  sym_valid   [0:MAX_SYMBLS-1];
    integer              k;

    // State encodings for the parser FSM
    localparam [4:0] P_IDLE         = 5'd0;
    localparam [4:0] P_FETCH        = 5'd1;
    localparam [4:0] P_LINE_START   = 5'd2;
    localparam [4:0] P_LABEL_COLON  = 5'd3; 
    localparam [4:0] P_AFTER_LABEL  = 5'd4; 
    localparam [4:0] P_DISPATCH     = 5'd5;
    localparam [4:0] P_EXPECT_RA    = 5'd6;
    localparam [4:0] P_EXPECT_C1    = 5'd7;
    localparam [4:0] P_EXPECT_RB    = 5'd8;
    localparam [4:0] P_EXPECT_C2    = 5'd9;
    localparam [4:0] P_EXPECT_RC    = 5'd10;
    localparam [4:0] P_EXPECT_IMM   = 5'd11;
    localparam [4:0] P_EXPECT_LP    = 5'd12;
    localparam [4:0] P_EXPECT_RM    = 5'd13;
    localparam [4:0] P_EXPECT_RP    = 5'd14;
    localparam [4:0] P_EMIT         = 5'd15;
    localparam [4:0] P_EXPECT_EOL   = 5'd16;
    localparam [4:0] P_CHECK_SYMS   = 5'd17;
    localparam [4:0] P_LEX_REWIND   = 5'd18; // 1-cycle wait after lex_reset before P_FETCH
    localparam [4:0] P_DONE         = 5'd19;

    reg [4:0]            parse_state;
    reg [4:0]            return_state;
    reg                  pass; // 0 = Pass 1, 1 = Pass 2
    reg [RAM_ADDR_W-1:0] loc_ctr;
    reg [4:0]            stmt_op;
    reg [2:0]            rA, rB, rC;
    reg                  imm_is_id;
    reg signed [15:0]    imm_val;
    reg [47:0]           imm_key;
    reg [47:0]           label_key;
    reg [5:0]            sym_idx;
    reg [5:0]            sym_count;
    
    // State encodings for the lexer FSM
    localparam [3:0] L_IDLE    = 4'd0; 
    localparam [3:0] L_WAIT    = 4'd1;
    localparam [3:0] L_SKIP    = 4'd2; 
    localparam [3:0] L_COMMENT = 4'd3; 
    localparam [3:0] L_REG     = 4'd4; 
    localparam [3:0] L_INT     = 4'd5; 
    localparam [3:0] L_WORD    = 4'd6; 
    localparam [3:0] L_DONE    = 4'd7;
        
    // -----------------------------------------------------------
    // Token Type Constants (right from E20TerminalSet, mostly...)
    // -----------------------------------------------------------
    localparam [4:0] TOK_INVALID = 5'd0;

    // R-type instructions
    localparam [4:0] TOK_ADD     = 5'd1;
    localparam [4:0] TOK_SUB     = 5'd2;
    localparam [4:0] TOK_OR      = 5'd3;
    localparam [4:0] TOK_AND     = 5'd4;
    localparam [4:0] TOK_SLT     = 5'd5;
    localparam [4:0] TOK_JR      = 5'd6;

    // I-type & J-type instructions
    localparam [4:0] TOK_SLTI    = 5'd7;
    localparam [4:0] TOK_JEQ     = 5'd8;
    localparam [4:0] TOK_ADDI    = 5'd9;
    localparam [4:0] TOK_J       = 5'd10;
    localparam [4:0] TOK_JAL     = 5'd11;

    // M-type instructions
    localparam [4:0] TOK_LW      = 5'd12;
    localparam [4:0] TOK_SW      = 5'd13;

    // Pseudo-instructions
    localparam [4:0] TOK_MOVI    = 5'd14;
    localparam [4:0] TOK_NOP     = 5'd15;
    localparam [4:0] TOK_HALT    = 5'd16;

    // Operands & directive
    localparam [4:0] TOK_REG     = 5'd17;
    localparam [4:0] TOK_INT     = 5'd18;
    localparam [4:0] TOK_ID      = 5'd19;
    localparam [4:0] TOK_FILL    = 5'd20;

    // Punctuation & control characters
    localparam [4:0] TOK_COMMA   = 5'd21;
    localparam [4:0] TOK_COLON   = 5'd22;
    localparam [4:0] TOK_LPAREN  = 5'd23;
    localparam [4:0] TOK_RPAREN  = 5'd24;
    localparam [4:0] TOK_NL      = 5'd25;
    localparam [4:0] TOK_EOT     = 5'd26;
    
    // Token streaming cursor and cross FSM variables
    reg [3:0]             lex_state;
    reg [BUFR_ADDR_W-1:0] char_idx;
    reg                   lex_reset; // 1-cycle pulse from parse_state to rewind char_idx
    reg                   lex_req;   // 1-cycle pulse from parse_state
    reg                   tok_valid; // 1-cycle pulse to parse_state
    reg                   bram_wait; // 1-cycle guard for synchronous BRAM reads
    reg [4:0]             tok_type;
    reg signed [15:0]     tok_val;   // Reg index (0..7) or parsed integer
    reg [47:0]            word_buf;  // Packs up to 6 lowercased ASCII chars
    reg [3:0]             word_len;
    reg                   int_neg;
    reg                   int_hex;
    
    /*
    
        To avoid having to write character matching logic in the lexer,
        I will instead use functions to define the analogous C++ logic
        used for token identification, conditional ranges will be used
        because ASCII characters are encoded sequentially
        
    */
    
    function [7:0] to_lower(input [7:0] ch);
        to_lower = (ch >= "A" && ch <= "Z") ? (ch + 8'd32) : ch;
    endfunction

    function is_alpha(input [7:0] ch);
        is_alpha = (ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z");
    endfunction
    
    function is_digit(input [7:0] ch);
        is_digit = (ch >= "0" && ch <= "9");
    endfunction

    function is_hex_digit(input [7:0] ch);
        is_hex_digit = is_digit(ch) || (ch >= "a" && ch <= "f") || (ch >= "A" && ch <= "F");
    endfunction

    function [3:0] hex_val(input [7:0] ch);
        if (ch >= "0" && ch <= "9")      hex_val = ch[3:0];
        else if (ch >= "a" && ch <= "f") hex_val = (ch - "a") + 4'd10;
        else if (ch >= "A" && ch <= "F") hex_val = (ch - "A") + 4'd10;
        else                             hex_val = 4'd0;
    endfunction

    function is_word_char(input [7:0] ch);
        is_word_char = is_alpha(ch) || is_digit(ch) || (ch == "_");
    endfunction
    
    // This function is analogous to the C++ E20 keywordmap
    function [4:0] match_keyword(input [47:0] buf48, input [3:0] len);
        case (len)
            4'd1: if (buf48[7:0]  == "j")      match_keyword = TOK_J;
                  else                         match_keyword = TOK_ID;
            4'd2: case (buf48[15:0])
                      "or": match_keyword = TOK_OR;
                      "jr": match_keyword = TOK_JR;
                      "lw": match_keyword = TOK_LW;
                      "sw": match_keyword = TOK_SW;
                      default: match_keyword = TOK_ID;
                  endcase
            4'd3: case (buf48[23:0])
                      "add": match_keyword = TOK_ADD;
                      "sub": match_keyword = TOK_SUB;
                      "and": match_keyword = TOK_AND;
                      "slt": match_keyword = TOK_SLT;
                      "jeq": match_keyword = TOK_JEQ;
                      "jal": match_keyword = TOK_JAL;
                      "nop": match_keyword = TOK_NOP;
                      default: match_keyword = TOK_ID;
                  endcase
            4'd4: case (buf48[31:0])
                      "slti": match_keyword = TOK_SLTI;
                      "addi": match_keyword = TOK_ADDI;
                      "movi": match_keyword = TOK_MOVI;
                      "halt": match_keyword = TOK_HALT;
                      default: match_keyword = TOK_ID;
                  endcase
            4'd5: if (buf48[39:0] == ".fill") match_keyword = TOK_FILL;
                  else                        match_keyword = TOK_ID;
            default: match_keyword = TOK_ID;
        endcase
    endfunction
    
    // Streaming lexer FSM
    always @(posedge clk25MHz) begin
        if (reset) begin
            lex_state <= L_IDLE;
            char_idx  <= {BUFR_ADDR_W{1'b0}};
            src_addr  <= {BUFR_ADDR_W{1'b0}};
            tok_valid <= 1'b0;
            bram_wait <= 1'b0;
            tok_type  <= TOK_INVALID;
            tok_val   <= 16'sd0;
            word_buf  <= 48'd0;
            word_len  <= 4'd0;
            int_neg   <= 1'b0;
            int_hex   <= 1'b0;
            err_lex   <= 1'b0;
        end else begin
            tok_valid <= 1'b0; // Default 1-cycle strobe

            if (bram_wait) begin
                bram_wait <= 1'b0;
            end else begin
                case (lex_state)
                    L_IDLE: begin
                        if (lex_reset) begin
                            char_idx <= {BUFR_ADDR_W{1'b0}};
                            src_addr <= {BUFR_ADDR_W{1'b0}};
                            err_lex  <= 1'b0;
                        end else if (lex_req) begin
                            if (char_idx >= BUFR_SIZE) begin
                                tok_type  <= TOK_EOT;
                                lex_state <= L_DONE;
                            end else begin
                                src_addr  <= char_idx;
                                bram_wait <= 1'b1;
                                lex_state <= L_SKIP;
                            end
                        end
                    end

                    L_SKIP: begin
                        // End of transmission or null terminator
                        if (src_char == 8'h04 || src_char == 8'h00) begin
                            tok_type  <= TOK_EOT;
                            lex_state <= L_DONE;
                        end
                        // Whitespace: skip space, tab, CR
                        else if (src_char == " " || src_char == "\t" || src_char == 8'h0D) begin
                            if (char_idx + 1 >= BUFR_SIZE) begin
                                char_idx  <= char_idx + 1'b1;
                                tok_type  <= TOK_EOT;
                                lex_state <= L_DONE;
                            end else begin
                                char_idx  <= char_idx + 1'b1;
                                src_addr  <= char_idx + 1'b1;
                                bram_wait <= 1'b1;
                            end
                        end
                        // Comment: skip '#' until newline or EOT
                        else if (src_char == "#") begin
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                            lex_state <= L_COMMENT;
                        end
                        // Single-character delimiters
                        else if (src_char == "\n") begin
                            tok_type  <= TOK_NL;
                            char_idx  <= char_idx + 1'b1;
                            lex_state <= L_DONE;
                        end else if (src_char == ",") begin
                            tok_type  <= TOK_COMMA;
                            char_idx  <= char_idx + 1'b1;
                            lex_state <= L_DONE;
                        end else if (src_char == ":") begin
                            tok_type  <= TOK_COLON;
                            char_idx  <= char_idx + 1'b1;
                            lex_state <= L_DONE;
                        end else if (src_char == "(") begin
                            tok_type  <= TOK_LPAREN;
                            char_idx  <= char_idx + 1'b1;
                            lex_state <= L_DONE;
                        end else if (src_char == ")") begin
                            tok_type  <= TOK_RPAREN;
                            char_idx  <= char_idx + 1'b1;
                            lex_state <= L_DONE;
                        end
                        // Register: $0..$7
                        else if (src_char == "$") begin
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                            lex_state <= L_REG;
                        end
                        // Integer literal (decimal or negative)
                        else if (is_digit(src_char)) begin
                            tok_val   <= {12'd0, src_char[3:0]};
                            int_neg   <= 1'b0;
                            int_hex   <= 1'b0;
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                            lex_state <= L_INT;
                        end else if (src_char == "-") begin
                            tok_val   <= 16'sd0;
                            int_neg   <= 1'b1;
                            int_hex   <= 1'b0;
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                            lex_state <= L_INT;
                        end
                        // Keyword, .fill directive, or identifier
                        else if (is_alpha(src_char) || src_char == "_" || src_char == ".") begin
                            word_buf  <= {40'd0, to_lower(src_char)};
                            word_len  <= 4'd1;
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                            lex_state <= L_WORD;
                        end
                        // Invalid character
                        else begin
                            tok_type  <= TOK_INVALID;
                            err_lex   <= 1'b1;
                            char_idx  <= char_idx + 1'b1;
                            lex_state <= L_DONE;
                        end
                    end

                    // Consume comment until '\n' (leave '\n' for next token)
                    L_COMMENT: begin
                        if (src_char == "\n" || src_char == 8'h04 || src_char == 8'h00 || char_idx >= BUFR_SIZE) begin
                            lex_state <= L_SKIP;
                        end else begin
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                        end
                    end

                    // Expect single digit '0'..'7' after '$'
                    L_REG: begin
                        if (src_char >= "0" && src_char <= "7") begin
                            tok_type <= TOK_REG;
                            tok_val  <= {13'd0, src_char[2:0]};
                            char_idx <= char_idx + 1'b1;
                        end else begin
                            tok_type <= TOK_INVALID;
                            err_lex  <= 1'b1;
                        end
                        lex_state <= L_DONE;
                    end

                    // Accumulate decimal or 0x hex integer
                    L_INT: begin
                        if (char_idx >= BUFR_SIZE) begin
                            tok_type  <= TOK_INT;
                            tok_val   <= int_neg ? -tok_val : tok_val;
                            lex_state <= L_DONE;
                        end else if (!int_hex && tok_val == 16'sd0 && (src_char == "x" || src_char == "X")) begin
                            int_hex   <= 1'b1;
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                        end else if (int_hex && is_hex_digit(src_char)) begin
                            tok_val   <= (tok_val << 4) | {12'd0, hex_val(src_char)};
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                        end else if (!int_hex && is_digit(src_char)) begin
                            tok_val   <= (tok_val * 16'sd10) + {12'd0, src_char[3:0]};
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                        end else begin
                            tok_type  <= TOK_INT;
                            tok_val   <= int_neg ? -tok_val : tok_val;
                            lex_state <= L_DONE;
                        end
                    end

                    // Read identifier/keyword characters into 48-bit shift buffer
                    L_WORD: begin
                        if (char_idx < BUFR_SIZE && is_word_char(src_char)) begin
                            if (word_len < 4'd6) begin
                                word_buf <= {word_buf[39:0], to_lower(src_char)};
                            end
                            word_len  <= word_len + 1'b1;
                            char_idx  <= char_idx + 1'b1;
                            src_addr  <= char_idx + 1'b1;
                            bram_wait <= 1'b1;
                        end else begin
                            tok_type  <= match_keyword(word_buf, word_len);
                            lex_state <= L_DONE;
                        end
                    end

                    L_DONE: begin
                        tok_valid <= 1'b1;
                        lex_state <= L_IDLE;
                    end

                    default: lex_state <= L_IDLE;
                endcase
            end
        end
    end
    
    // Very simple iterative symbol resolution function
    function [5:0] find_sym(input [47:0] key);
        integer idx;
        begin
            find_sym = MAX_SYMBLS[5:0];
            for (idx = 0; idx < MAX_SYMBLS; idx = idx + 1) begin
                if (sym_valid[idx] && sym_key[idx] == key)
                    find_sym = idx[5:0];
            end
        end
    endfunction
    
    // LL(1) Parser FSM
    always @(posedge clk25MHz) begin
        if (reset) begin
            parse_state  <= P_IDLE;
            return_state <= P_IDLE;
            lex_reset    <= 1'b0;
            lex_req      <= 1'b0;
            pass         <= 1'b0;
            loc_ctr      <= {RAM_ADDR_W{1'b0}};
            ram_we       <= 1'b0;
            ram_addr     <= {RAM_ADDR_W{1'b0}};
            ram_wdata    <= 16'd0;
            busy         <= 1'b0;
            done         <= 1'b0;
            err_syntax   <= 1'b0;
            err_symbol   <= 1'b0;
            word_count   <= {RAM_ADDR_W{1'b0}};
            sym_count    <= 6'd0;
            for (k = 0; k < MAX_SYMBLS; k = k + 1) begin
                sym_valid[k]   <= 1'b0;
                sym_defined[k] <= 1'b0;
                sym_addr[k]    <= {RAM_ADDR_W{1'b0}};
                sym_key[k]     <= 48'd0;
            end
        end else begin
            // Default 1-cycle strobes
            lex_reset <= 1'b0;
            lex_req   <= 1'b0;
            ram_we    <= 1'b0;
            done      <= 1'b0;

            case (parse_state)
                P_IDLE: begin
                    if (start) begin
                        busy       <= 1'b1;
                        pass       <= 1'b0; // Start Pass 1
                        loc_ctr    <= {RAM_ADDR_W{1'b0}};
                        err_syntax <= 1'b0;
                        err_symbol <= 1'b0;
                        sym_count  <= 6'd0;
                        for (k = 0; k < MAX_SYMBLS; k = k + 1) begin
                            sym_valid[k]   <= 1'b0;
                            sym_defined[k] <= 1'b0;
                        end
                        lex_reset   <= 1'b1;
                        parse_state <= P_LEX_REWIND;
                    end
                end

                // Give lex_state 1 cycle to clear char_idx before issuing lex_req
                P_LEX_REWIND: begin
                    lex_req      <= 1'b1;
                    return_state <= P_LINE_START;
                    parse_state  <= P_FETCH;
                end

                // Wait for streaming lexer to pulse tok_valid
                P_FETCH: begin
                    if (tok_valid) begin
                        if (tok_type == TOK_INVALID) begin
                            err_syntax  <= 1'b1;
                            busy        <= 1'b0;
                            parse_state <= P_IDLE;
                        end else begin
                            parse_state <= return_state;
                        end
                    end
                end

                P_LINE_START: begin
                    if (tok_type == TOK_EOT) begin
                        if (!pass) begin
                            sym_idx     <= 6'd0;
                            parse_state <= P_CHECK_SYMS;
                        end else begin
                            word_count  <= loc_ctr;
                            parse_state <= P_DONE;
                        end
                    end else if (tok_type == TOK_NL) begin
                        lex_req      <= 1'b1;
                        return_state <= P_LINE_START;
                        parse_state  <= P_FETCH;
                    end else if (tok_type == TOK_ID) begin
                        label_key    <= word_buf;
                        lex_req      <= 1'b1;
                        return_state <= P_LABEL_COLON;
                        parse_state  <= P_FETCH;
                    end else begin
                        parse_state <= P_DISPATCH;
                    end
                end

                P_LABEL_COLON: begin
                    if (tok_type != TOK_COLON) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        if (!pass) begin
                            if (find_sym(label_key) < MAX_SYMBLS) begin
                                if (sym_defined[find_sym(label_key)]) begin
                                    err_symbol  <= 1'b1; // Duplicate label
                                    busy        <= 1'b0;
                                    parse_state <= P_IDLE;
                                end else begin
                                    sym_addr[find_sym(label_key)]    <= loc_ctr;
                                    sym_defined[find_sym(label_key)] <= 1'b1;
                                end
                            end else begin
                                if (sym_count < MAX_SYMBLS) begin
                                    sym_key[sym_count]     <= label_key;
                                    sym_addr[sym_count]    <= loc_ctr;
                                    sym_defined[sym_count] <= 1'b1;
                                    sym_valid[sym_count]   <= 1'b1;
                                    sym_count              <= sym_count + 1'b1;
                                end else begin
                                    err_symbol  <= 1'b1;
                                    busy        <= 1'b0;
                                    parse_state <= P_IDLE;
                                end
                            end
                        end
                        lex_req      <= 1'b1;
                        return_state <= P_AFTER_LABEL;
                        parse_state  <= P_FETCH;
                    end
                end

                // Allow standalone label lines (label:\n) without advancing loc_ctr
                P_AFTER_LABEL: begin
                    if (tok_type == TOK_NL || tok_type == TOK_EOT) begin
                        parse_state <= P_LINE_START;
                    end else begin
                        parse_state <= P_DISPATCH;
                    end
                end

                P_DISPATCH: begin
                    stmt_op   <= tok_type;
                    imm_is_id <= 1'b0;
                    case (tok_type)
                        TOK_ADD, TOK_SUB, TOK_OR, TOK_AND, TOK_SLT,
                        TOK_JR, TOK_SLTI, TOK_ADDI, TOK_JEQ,
                        TOK_LW, TOK_SW, TOK_MOVI: begin
                            lex_req      <= 1'b1;
                            return_state <= P_EXPECT_RA;
                            parse_state  <= P_FETCH;
                        end
                        TOK_J, TOK_JAL, TOK_FILL: begin
                            lex_req      <= 1'b1;
                            return_state <= P_EXPECT_IMM;
                            parse_state  <= P_FETCH;
                        end
                        TOK_NOP, TOK_HALT: begin
                            parse_state <= P_EMIT;
                        end
                        default: begin
                            err_syntax  <= 1'b1;
                            busy        <= 1'b0;
                            parse_state <= P_IDLE;
                        end
                    endcase
                end

                P_EXPECT_RA: begin
                    if (tok_type != TOK_REG) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        rA <= tok_val[2:0];
                        if (stmt_op == TOK_JR) begin
                            parse_state <= P_EMIT;
                        end else begin
                            lex_req      <= 1'b1;
                            return_state <= P_EXPECT_C1;
                            parse_state  <= P_FETCH;
                        end
                    end
                end

                P_EXPECT_C1: begin
                    if (tok_type != TOK_COMMA) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        lex_req      <= 1'b1;
                        return_state <= (stmt_op == TOK_LW || stmt_op == TOK_SW || stmt_op == TOK_MOVI)
                                        ? P_EXPECT_IMM : P_EXPECT_RB;
                        parse_state  <= P_FETCH;
                    end
                end

                P_EXPECT_RB: begin
                    if (tok_type != TOK_REG) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        rB           <= tok_val[2:0];
                        lex_req      <= 1'b1;
                        return_state <= P_EXPECT_C2;
                        parse_state  <= P_FETCH;
                    end
                end

                P_EXPECT_C2: begin
                    if (tok_type != TOK_COMMA) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        lex_req      <= 1'b1;
                        return_state <= (stmt_op == TOK_SLTI || stmt_op == TOK_ADDI || stmt_op == TOK_JEQ)
                                        ? P_EXPECT_IMM : P_EXPECT_RC;
                        parse_state  <= P_FETCH;
                    end
                end

                P_EXPECT_RC: begin
                    if (tok_type != TOK_REG) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        rC          <= tok_val[2:0];
                        parse_state <= P_EMIT;
                    end
                end

                P_EXPECT_IMM: begin
                    if (tok_type == TOK_INT) begin
                        imm_is_id <= 1'b0;
                        imm_val   <= tok_val;
                    end else if (tok_type == TOK_ID) begin
                        imm_is_id <= 1'b1;
                        imm_key   <= word_buf;
                    end else begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end
                    if (tok_type == TOK_INT || tok_type == TOK_ID) begin
                        if (stmt_op == TOK_LW || stmt_op == TOK_SW) begin
                            lex_req      <= 1'b1;
                            return_state <= P_EXPECT_LP;
                            parse_state  <= P_FETCH;
                        end else begin
                            parse_state <= P_EMIT;
                        end
                    end
                end

                P_EXPECT_LP: begin
                    if (tok_type != TOK_LPAREN) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        lex_req      <= 1'b1;
                        return_state <= P_EXPECT_RM;
                        parse_state  <= P_FETCH;
                    end
                end

                P_EXPECT_RM: begin
                    if (tok_type != TOK_REG) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        rB           <= tok_val[2:0]; // addr register
                        lex_req      <= 1'b1;
                        return_state <= P_EXPECT_RP;
                        parse_state  <= P_FETCH;
                    end
                end

                P_EXPECT_RP: begin
                    if (tok_type != TOK_RPAREN) begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        parse_state <= P_EMIT;
                    end
                end

                P_EMIT: begin
                    if (!pass) begin
                        // Pass 1: record unresolved ("U") symbol use if new
                        if (imm_is_id && find_sym(imm_key) == MAX_SYMBLS) begin
                            if (sym_count < MAX_SYMBLS) begin
                                sym_key[sym_count]     <= imm_key;
                                sym_addr[sym_count]    <= {RAM_ADDR_W{1'b0}};
                                sym_defined[sym_count] <= 1'b0; // "U"
                                sym_valid[sym_count]   <= 1'b1;
                                sym_count              <= sym_count + 1'b1;
                            end else begin
                                err_symbol  <= 1'b1;
                                busy        <= 1'b0;
                                parse_state <= P_IDLE;
                            end
                        end
                    end else begin
                        // Pass 2: resolve symbol & write 16-bit word to E20 RAM
                        ram_we   <= 1'b1;
                        ram_addr <= loc_ctr;
                        begin : encode_blk
                            reg signed [15:0] resolved;
                            resolved = imm_is_id ? {3'd0, sym_addr[find_sym(imm_key)]} : imm_val;
                            case (stmt_op)
                                TOK_ADD:  ram_wdata <= {3'b000, rB, rC, rA, 4'b0000};
                                TOK_SUB:  ram_wdata <= {3'b000, rB, rC, rA, 4'b0001};
                                TOK_OR:   ram_wdata <= {3'b000, rB, rC, rA, 4'b0010};
                                TOK_AND:  ram_wdata <= {3'b000, rB, rC, rA, 4'b0011};
                                TOK_SLT:  ram_wdata <= {3'b000, rB, rC, rA, 4'b0100};
                                TOK_JR:   ram_wdata <= {3'b000, rA, 3'b000, 3'b000, 4'b1000};
                                TOK_ADDI: ram_wdata <= {3'b001, rB, rA, resolved[6:0]};
                                TOK_MOVI: ram_wdata <= {3'b001, 3'b000, rA, resolved[6:0]};
                                TOK_J:    ram_wdata <= {3'b010, resolved[12:0]};
                                TOK_HALT: ram_wdata <= {3'b010, loc_ctr[12:0]};
                                TOK_JAL:  ram_wdata <= {3'b011, resolved[12:0]};
                                TOK_LW:   ram_wdata <= {3'b100, rB, rA, resolved[6:0]};
                                TOK_SW:   ram_wdata <= {3'b101, rB, rA, resolved[6:0]};
                                TOK_JEQ:  begin
                                    if (imm_is_id)
                                        resolved = resolved - (loc_ctr + 1'b1);
                                    ram_wdata <= {3'b110, rA, rB, resolved[6:0]};
                                end
                                TOK_SLTI: ram_wdata <= {3'b111, rB, rA, resolved[6:0]};
                                TOK_NOP:  ram_wdata <= 16'h0000;
                                TOK_FILL: ram_wdata <= resolved[15:0];
                                default:  ram_wdata <= 16'h0000;
                            endcase
                        end
                    end

                    loc_ctr      <= loc_ctr + 1'b1;
                    lex_req      <= 1'b1;
                    return_state <= P_EXPECT_EOL;
                    parse_state  <= P_FETCH;
                end

                P_EXPECT_EOL: begin
                    if (tok_type == TOK_NL || tok_type == TOK_EOT) begin
                        parse_state <= P_LINE_START;
                    end else begin
                        err_syntax  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end
                end

                P_CHECK_SYMS: begin
                    if (sym_idx >= MAX_SYMBLS) begin
                        // All symbols defined -> rewind lexer & start Pass 2
                        pass        <= 1'b1;
                        loc_ctr     <= {RAM_ADDR_W{1'b0}};
                        lex_reset   <= 1'b1;
                        parse_state <= P_LEX_REWIND;
                    end else if (sym_valid[sym_idx] && !sym_defined[sym_idx]) begin
                        err_symbol  <= 1'b1;
                        busy        <= 1'b0;
                        parse_state <= P_IDLE;
                    end else begin
                        sym_idx <= sym_idx + 1'b1;
                    end
                end

                P_DONE: begin
                    done        <= 1'b1;
                    busy        <= 1'b0;
                    parse_state <= P_IDLE;
                end

                default: parse_state <= P_IDLE;
            endcase
        end
    end
    
endmodule
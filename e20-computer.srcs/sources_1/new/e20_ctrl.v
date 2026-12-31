`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 10:33:11 PM
// Design Name: 
// Module Name: e20_ctrl
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: Taking directly from the Signals struct and ControlModule
//              class in the C++ implementation, this Verilog module simply
//              combines the two to create the E20's control module...
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns / 1ps

module e20_ctrl (
    // Straight from the manual bruh...
    input  wire [2:0] opcode,
    input  wire [3:0] func,
    input  wire       eq,
    output reg  [2:0] func_alu,
    output reg        mux_alu,
    output reg  [1:0] mux_pc,
    output reg        mux_rf,
    output reg  [1:0] mux_tgt,
    output reg  [1:0] mux_dst,
    output reg        we_rf,
    output reg        we_dmem
);

    /*
        
        The encodings below are from the control signal table in the
        manual, I will note that this was done to make the signal
        encoding logic a bit easier to follow (as opposed to using the
        binary literal values like I (somewhat mistakenly) did in the C++
        reference
        
    */
    
    
    // Opcodes (instr[15:13])
    localparam OP_ALU  = 3'b000; // Covers add, sub, and, or, slt, jr
    localparam OP_ADDI = 3'b001;
    localparam OP_J    = 3'b010;
    localparam OP_JAL  = 3'b011;
    localparam OP_LW   = 3'b100;
    localparam OP_SW   = 3'b101;
    localparam OP_JEQ  = 3'b110;
    localparam OP_SLTI = 3'b111;

    // FUNC_alu values
    localparam ALU_ADD = 3'd0;
    localparam ALU_SUB = 3'd1;
    localparam ALU_AND = 3'd2;
    localparam ALU_OR  = 3'd3;
    localparam ALU_SLT = 3'd4;

    // MUX_alu values
    localparam MUX_ALU_REG = 1'b0;
    localparam MUX_ALU_IMM = 1'b1;

    // MUX_pc values
    localparam MUX_PC_ALU   = 2'd0; // jr
    localparam MUX_PC_INC   = 2'd1; // pc + 1
    localparam MUX_PC_BR    = 2'd2; // pc + 1 + imm7
    localparam MUX_PC_IMM13 = 2'd3; // 13-bit immediate (j, jal)

    // MUX_rf values
    localparam MUX_RF_RA = 1'b0;
    localparam MUX_RF_RC = 1'b1; // sw reads rC as data to store (Wait: see note below!)

    // MUX_tgt values
    localparam MUX_TGT_ALU  = 2'd0;
    localparam MUX_TGT_PC1  = 2'd1; // pc + 1 (jal)
    localparam MUX_TGT_DMEM = 2'd2; // lw

    // MUX_dst values
    localparam MUX_DST_RB = 2'd0;
    localparam MUX_DST_RC = 2'd1;
    localparam MUX_DST_R7 = 2'd2; // literal 7 (jal)

    always @(*) begin
        // Safe defaults (no writes, advance pc + 1)
        func_alu = ALU_ADD;
        mux_alu  = MUX_ALU_REG;
        mux_pc   = MUX_PC_INC;
        mux_rf   = MUX_RF_RA;
        mux_tgt  = MUX_TGT_ALU;
        mux_dst  = MUX_DST_RB;
        we_rf    = 1'b0;
        we_dmem  = 1'b0;

        case (opcode)
            OP_ALU: begin
                case (func)
                    4'b0000: begin // add
                        func_alu = ALU_ADD;
                        mux_alu  = MUX_ALU_REG;
                        mux_dst  = MUX_DST_RC;
                        mux_tgt  = MUX_TGT_ALU;
                        we_rf    = 1'b1;
                    end
                    4'b0001: begin // sub
                        func_alu = ALU_SUB;
                        mux_alu  = MUX_ALU_REG;
                        mux_dst  = MUX_DST_RC;
                        mux_tgt  = MUX_TGT_ALU;
                        we_rf    = 1'b1;
                    end
                    4'b0010: begin // or
                        func_alu = ALU_OR;
                        mux_alu  = MUX_ALU_REG;
                        mux_dst  = MUX_DST_RC;
                        mux_tgt  = MUX_TGT_ALU;
                        we_rf    = 1'b1;
                    end
                    4'b0011: begin // and
                        func_alu = ALU_AND;
                        mux_alu  = MUX_ALU_REG;
                        mux_dst  = MUX_DST_RC;
                        mux_tgt  = MUX_TGT_ALU;
                        we_rf    = 1'b1;
                    end
                    4'b0100: begin // slt
                        func_alu = ALU_SLT;
                        mux_alu  = MUX_ALU_REG;
                        mux_dst  = MUX_DST_RC;
                        mux_tgt  = MUX_TGT_ALU;
                        we_rf    = 1'b1;
                    end
                    4'b1000: begin // jr
                        func_alu = ALU_ADD;
                        mux_alu  = MUX_ALU_REG;
                        mux_pc   = MUX_PC_ALU;
                        we_rf    = 1'b0;
                    end
                    default: ; // treat unknown func as NOP
                endcase
            end

            OP_ADDI: begin
                func_alu = ALU_ADD;
                mux_alu  = MUX_ALU_IMM;
                mux_dst  = MUX_DST_RB;
                mux_tgt  = MUX_TGT_ALU;
                we_rf    = 1'b1;
            end

            OP_J: begin
                mux_pc = MUX_PC_IMM13;
            end

            OP_JAL: begin
                mux_pc  = MUX_PC_IMM13;
                mux_dst = MUX_DST_R7;
                mux_tgt = MUX_TGT_PC1;
                we_rf   = 1'b1;
            end

            OP_LW: begin
                func_alu = ALU_ADD;
                mux_alu  = MUX_ALU_IMM;
                mux_dst  = MUX_DST_RB;
                mux_tgt  = MUX_TGT_DMEM;
                we_rf    = 1'b1;
            end

            OP_SW: begin
                func_alu = ALU_ADD;
                mux_alu  = MUX_ALU_IMM;
                we_dmem  = 1'b1;
            end

            OP_JEQ: begin
                func_alu = ALU_SUB;
                mux_alu  = MUX_ALU_REG;
                mux_pc   = eq ? MUX_PC_BR : MUX_PC_INC;
            end

            OP_SLTI: begin
                func_alu = ALU_SLT;
                mux_alu  = MUX_ALU_IMM;
                mux_dst  = MUX_DST_RB;
                mux_tgt  = MUX_TGT_ALU;
                we_rf    = 1'b1;
            end

            default: ;
        endcase
    end

endmodule
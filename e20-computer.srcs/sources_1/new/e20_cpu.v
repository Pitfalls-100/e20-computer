`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12/30/2026 10:45:37 PM
// Design Name: 
// Module Name: e20_cpu
// Project Name: e20-computer
// Target Devices: Basys3
// Tool Versions: Vivado 2026.1
// Description: A single-cycle implementation of the E20's datapah based on
//              my C++ reference and the E20 manual (specifically the
//              "Hardware: Single-cycle version")
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments: I was considering do multi-cycle (to the extent
//                      that I actually did do it in C++) but that wasn't
//                      really worth the extra effort to port to Verilog
//                      and I *briefly* considered the pipelined version
//                      but I'm not really trying to have to implement
//                      data and control hazard resolutions in either C++
//                      nor Verilog, so single-cycle it is (besides, I
//                      think that's more than enough for a shared 25MHz
//                      clock "Von Neumann" computer)
// 
//////////////////////////////////////////////////////////////////////////////////


module e20_cpu (
    input  wire         clk25MHz,
    input  wire         reset,
    input  wire         start,          // 1-cycle pulse to begin execution from PC=0
    output reg          running,        // High while executing
    output reg          halted,         // High after encountering halt (pc_next == pc)

    // Instruction memory port (read-only from CPU)
    output wire [12:0]  instr_mem_addr,
    input  wire [15:0]  instr_mem_data,

    // Data memory port (read/write)
    output wire         dmem_we,
    output wire [12:0]  dmem_addr,
    output wire [15:0]  dmem_wdata,
    input  wire [15:0]  dmem_rdata,

    // Trace output to display_fsm (153 bits)
    output wire         trace_we,
    output wire [152:0] trace_data
);

    // FSM States
    localparam [1:0] IDLE  = 2'b00;
    localparam [1:0] FETCH = 2'b01; // Wait 1 cycle for synchronous BRAM instr read
    localparam [1:0] EXEC  = 2'b10; // Decode, execute, writeback (non-lw), update PC
    localparam [1:0] MEM   = 2'b11; // 1-cycle synchronous BRAM read delay for lw

    reg [1:0]  state;
    reg [12:0] pc;
    reg [15:0] instr;
    // 1-cycle wait so e20_ram latches mem[0] after cpu_running goes high
    reg fetch_wait;

    // Instruction Field Decoding
    wire [2:0]  opcode     = instr[15:13];
    wire [2:0]  rA         = instr[12:10];
    wire [2:0]  rB         = instr[9:7];
    wire [2:0]  rC         = instr[6:4];
    wire [3:0]  func       = instr[3:0];
    wire [15:0] imm7_sext  = {{9{instr[6]}}, instr[6:0]};
    wire [15:0] imm13_zext = {3'b000, instr[12:0]};

    // Control Module Interconnects
    wire [2:0] func_alu;
    wire       mux_alu;
    wire [1:0] mux_pc;
    wire       mux_rf;
    wire [1:0] mux_tgt;
    wire [1:0] mux_dst;
    wire       we_rf;
    wire       we_dmem;
    wire       alu_eq;

    e20_ctrl ctrl_mod (
        .opcode   (opcode),
        .func     (func),
        .eq       (alu_eq),
        .func_alu (func_alu),
        .mux_alu  (mux_alu),
        .mux_pc   (mux_pc),
        .mux_rf   (mux_rf),
        .mux_tgt  (mux_tgt),
        .mux_dst  (mux_dst),
        .we_rf    (we_rf),
        .we_dmem  (we_dmem)
    );

    // Datapath Muxes
    wire [2:0] rf_src1 = rB;
    wire [2:0] rf_src2 = mux_rf ? rC : rA;
    wire [2:0] rf_tgt  = (mux_dst == 2'd0) ? rB :
                         (mux_dst == 2'd1) ? rC :
                         (mux_dst == 2'd2) ? 3'd7 : 3'd0;

    wire [15:0]  rf_src1_data;
    wire [15:0]  rf_src2_data;
    wire [127:0] regs_flat;
    wire [15:0]  alu_result;

    wire [15:0] pc_plus_1     = {3'b000, pc} + 16'd1;
    wire [15:0] pc_plus_1_imm = pc_plus_1 + imm7_sext;

    wire [15:0] rf_tgt_data = (mux_tgt == 2'd0) ? alu_result :
                              (mux_tgt == 2'd1) ? pc_plus_1  :
                              (mux_tgt == 2'd2) ? dmem_rdata : 16'd0;

    // Register File
    wire is_lw    = (opcode == 3'b100);
    wire rf_clear = (state == IDLE) && start;
    wire rf_we    = ((state == EXEC) && we_rf && !is_lw) ||
                    ((state == MEM)  && we_rf);

    e20_regfile gprs (
        .clk25MHz  (clk25MHz),
        .reset     (reset),
        .clear     (rf_clear),
        .we_rf     (rf_we),
        .tgt       (rf_tgt),
        .tgt_data  (rf_tgt_data),
        .src1      (rf_src1),
        .src2      (rf_src2),
        .src1_data (rf_src1_data),
        .src2_data (rf_src2_data),
        .regs_flat (regs_flat)
    );

    // ALU
    wire [15:0] alu_in_a = mux_alu ? imm7_sext : rf_src1_data;
    wire [15:0] alu_in_b = rf_src2_data;

    e20_alu alu (
        .a        (alu_in_a),
        .b        (alu_in_b),
        .func_alu (func_alu),
        .result   (alu_result),
        .eq       (alu_eq)
    );

    // Next PC Logic
    wire [12:0] pc_next = (mux_pc == 2'd0) ? alu_result[12:0]    :
                          (mux_pc == 2'd1) ? pc_plus_1[12:0]     :
                          (mux_pc == 2'd2) ? pc_plus_1_imm[12:0] :
                                             imm13_zext[12:0];

    // External Memory Interfaces
    // In e20_cpu.v, when IDLE sees start, hold instr_mem_addr at 0 so e20_ram latches mem[0]
    assign instr_mem_addr = (state == IDLE) ? 13'd0 :
                            (state == EXEC || state == MEM) ? pc_next : pc;
    assign dmem_addr      = alu_result[12:0];
    assign dmem_wdata     = rf_src1_data;
    assign dmem_we        = (state == EXEC) && we_dmem;

    // Trace capture: log 1 row per executed instruction
    assign trace_we   = ((state == EXEC) && !is_lw) || (state == MEM);
    assign trace_data = {
        pc,
        regs_flat,
        func_alu,
        mux_alu,
        mux_pc,
        mux_rf,
        mux_tgt,
        mux_dst,
        we_rf
    };

    // CPU Datapath FSM
    always @(posedge clk25MHz) begin
        if (reset) begin
            state      <= IDLE;
            pc         <= 13'd0;
            instr      <= 16'd0;
            running    <= 1'b0;
            halted     <= 1'b0;
            fetch_wait <= 1'b0;
        end
        
        else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        pc         <= 13'd0;
                        running    <= 1'b1;
                        halted     <= 1'b0;
                        fetch_wait <= 1'b1; // wait 1 cycle for mem[0]
                        state      <= FETCH;
                    end
                end

                FETCH: begin
                    if (fetch_wait) begin
                        fetch_wait <= 1'b0; // e20_ram is now outputting mem[0]
                    end
                    
                    else begin
                        instr <= instr_mem_data;
                        state <= EXEC;
                    end
                end

                EXEC: begin
                    if (is_lw) begin
                        state <= MEM;
                    end
                    
                    else if (pc_next == pc) begin
                        // Self-jump halt convention (j . / halt)
                        running <= 1'b0;
                        halted  <= 1'b1;
                        state   <= IDLE;
                    end
                    
                    else begin
                        pc    <= pc_next;
                        state <= FETCH;
                    end
                end

                MEM: begin
                    // dmem_rdata is now valid; rf_we fires on this clock edge
                    pc    <= pc_next;
                    state <= FETCH;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
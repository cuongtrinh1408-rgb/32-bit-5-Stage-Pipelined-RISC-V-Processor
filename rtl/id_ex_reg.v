`timescale 1ns/1ps
`default_nettype none

// On an ID stall the previous instruction leaves EX normally. A bubble takes
// its place. Holding ID/EX would send that same instruction to EX twice.
module id_ex_reg (
    input  wire        clk, rst, flush, stall,
    input  wire        id_valid,
    input  wire [31:0] id_pc, id_instr,
    input  wire [4:0]  id_rs1, id_rs2, id_rd,
    input  wire [31:0] id_a, id_b, id_imm,
    input  wire [3:0]  id_alu_op,
    input  wire        id_alu_src_imm,
    input  wire        id_reg_write, id_mem_read, id_mem_write,
    input  wire [1:0]  id_branch,
    output reg         ex_valid,
    output reg  [31:0] ex_pc, ex_instr,
    output reg  [4:0]  ex_rs1, ex_rs2, ex_rd,
    output reg  [31:0] ex_a, ex_b, ex_imm,
    output reg  [3:0]  ex_alu_op,
    output reg         ex_alu_src_imm,
    output reg         ex_reg_write, ex_mem_read, ex_mem_write,
    output reg  [1:0]  ex_branch
);
    always @(posedge clk) begin
        if (rst || flush || stall || !id_valid) begin
            ex_valid       <= 1'b0;
            ex_pc          <= 32'd0;
            ex_instr       <= 32'd0;
            ex_rs1         <= 5'd0;
            ex_rs2         <= 5'd0;
            ex_rd          <= 5'd0;
            ex_a           <= 32'd0;
            ex_b           <= 32'd0;
            ex_imm         <= 32'd0;
            ex_alu_op      <= 4'd0;
            ex_alu_src_imm <= 1'b0;
            ex_reg_write   <= 1'b0;
            ex_mem_read    <= 1'b0;
            ex_mem_write   <= 1'b0;
            ex_branch      <= 2'd0;
        end else begin
            ex_valid       <= 1'b1;
            ex_pc          <= id_pc;
            ex_instr       <= id_instr;
            ex_rs1         <= id_rs1;
            ex_rs2         <= id_rs2;
            ex_rd          <= id_rd;
            ex_a           <= id_a;
            ex_b           <= id_b;
            ex_imm         <= id_imm;
            ex_alu_op      <= id_alu_op;
            ex_alu_src_imm <= id_alu_src_imm;
            ex_reg_write   <= id_reg_write;
            ex_mem_read    <= id_mem_read;
            ex_mem_write   <= id_mem_write;
            ex_branch      <= id_branch;
        end
    end
endmodule

`default_nettype wire

`timescale 1ns/1ps
`default_nettype none

// IF and ID with the two pipeline registers. The complete core drives stall,
// redirect and WB. The isolated front-end bench can drive them independently.
module rv32_frontend (
    input  wire        clk, rst,
    input  wire [31:0] instr,
    input  wire        stall, redirect,
    input  wire [31:0] redirect_pc,
    input  wire        wb_we,
    input  wire [4:0]  wb_rd,
    input  wire [31:0] wb_data,
    output wire [31:0] pc,
    output wire        id_valid, id_illegal,
    output wire [31:0] id_pc, id_instr,
    output wire [4:0]  id_rs1, id_rs2,
    output wire        ex_valid,
    output wire [31:0] ex_pc, ex_instr,
    output wire [4:0]  ex_rs1, ex_rs2, ex_rd,
    output wire [31:0] ex_a, ex_b, ex_imm,
    output wire [3:0]  ex_alu_op,
    output wire        ex_alu_src_imm,
    output wire        ex_reg_write, ex_mem_read, ex_mem_write,
    output wire [1:0]  ex_branch
);
    wire bad_encoding;
    wire [4:0] id_rd;
    wire [31:0] id_a, id_b, id_imm;
    wire [3:0] id_alu_op;
    wire id_alu_src_imm, id_reg_write, id_mem_read, id_mem_write;
    wire [1:0] id_branch;

    // Keep an unsupported word in ID so id_pc identifies it. An older branch
    // may still squash the word. Older writes must survive stalls and redirects.
    assign id_illegal = id_valid && bad_encoding && !rst && !redirect;
    wire hold_id = stall || id_illegal;

    rv32_fetch fetch (
        .clk(clk), .rst(rst), .instr(instr), .stall(hold_id),
        .redirect(redirect), .redirect_pc(redirect_pc),
        .pc(pc), .id_valid(id_valid), .id_pc(id_pc), .id_instr(id_instr)
    );

    rv32_decode decode (
        .instr(id_instr), .illegal(bad_encoding),
        .rs1(id_rs1), .rs2(id_rs2), .rd(id_rd), .imm(id_imm),
        .alu_op(id_alu_op), .alu_src_imm(id_alu_src_imm),
        .reg_write(id_reg_write), .mem_read(id_mem_read),
        .mem_write(id_mem_write), .branch(id_branch)
    );

    rv32_regfile rf (
        .clk(clk), .rst(rst), .wb_we(wb_we), .wb_rd(wb_rd), .wb_data(wb_data),
        .rs1(id_rs1), .rs2(id_rs2), .rdata1(id_a), .rdata2(id_b)
    );

    id_ex_reg id_ex (
        .clk(clk), .rst(rst), .flush(redirect), .stall(hold_id),
        .id_valid(id_valid), .id_pc(id_pc), .id_instr(id_instr),
        .id_rs1(id_rs1), .id_rs2(id_rs2), .id_rd(id_rd),
        .id_a(id_a), .id_b(id_b), .id_imm(id_imm),
        .id_alu_op(id_alu_op), .id_alu_src_imm(id_alu_src_imm),
        .id_reg_write(id_reg_write), .id_mem_read(id_mem_read),
        .id_mem_write(id_mem_write), .id_branch(id_branch),
        .ex_valid(ex_valid), .ex_pc(ex_pc), .ex_instr(ex_instr),
        .ex_rs1(ex_rs1), .ex_rs2(ex_rs2), .ex_rd(ex_rd),
        .ex_a(ex_a), .ex_b(ex_b), .ex_imm(ex_imm),
        .ex_alu_op(ex_alu_op), .ex_alu_src_imm(ex_alu_src_imm),
        .ex_reg_write(ex_reg_write), .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write), .ex_branch(ex_branch)
    );
endmodule

`default_nettype wire

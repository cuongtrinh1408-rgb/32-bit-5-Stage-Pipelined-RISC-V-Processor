`timescale 1ns/1ps
`default_nettype none

// In-order RV32I subset. Separate instruction and data ports take byte
// addresses, with combinational reads and rising-edge stores. Synchronous reset.
module rv32_pipeline #(
    parameter FORWARDING = 1'b1  // 0 recreates the milestone 3 interlock
) (
    input  wire        clk, rst,
    input  wire [31:0] instr, dmem_rdata,
    output wire [31:0] pc, dmem_addr, dmem_wdata,
    output wire        dmem_re, dmem_we,
    output wire        illegal,
    output wire [31:0] id_pc,
    // Retirement is sampled at the rising edge. Only wb_we writes a register.
    output wire        retire_valid, wb_we,
    output wire [31:0] wb_pc, wb_instr, wb_data,
    output wire [4:0]  wb_rd
);
    wire id_valid, stall, redirect, wait_for_data;
    wire [31:0] unused_id_instr, target;
    wire [4:0] id_rs1, id_rs2, ex_rs1, ex_rs2;
    wire ex_valid, ex_reg_write, ex_mem_read, ex_mem_write, ex_alu_src_imm;
    wire [31:0] ex_pc, ex_instr, ex_a, ex_b, ex_imm, ex_result, ex_store_data;
    wire [3:0] ex_alu_op;
    wire [1:0] ex_branch;
    wire [4:0] ex_rd, mem_rd;
    wire mem_valid, mem_reg_write, mem_read, mem_write;
    wire [31:0] mem_pc, mem_instr, mem_result, mem_store_data;
    wire wb_valid, wb_reg_write;
    wire [1:0] forward_a, forward_b, select_a, select_b;
    wire [31:0] src_a, src_b;

    // A taken branch cancels both younger instructions, even if ID was waiting.
    rv32_interlock #(.FORWARDING(FORWARDING)) interlock (
        .id_valid(id_valid), .rs1(id_rs1), .rs2(id_rs2),
        .ex_valid(ex_valid), .ex_reg_write(ex_reg_write), .ex_mem_read(ex_mem_read), .ex_rd(ex_rd),
        .mem_valid(mem_valid), .mem_reg_write(mem_reg_write), .mem_rd(mem_rd),
        .wait_for_data(wait_for_data)
    );
    assign stall = wait_for_data && !redirect && !rst;

    rv32_frontend frontend (
        .clk(clk), .rst(rst), .instr(instr), .pc(pc),
        .stall(stall), .redirect(redirect), .redirect_pc(target),
        .wb_we(wb_we), .wb_rd(wb_rd), .wb_data(wb_data),
        .id_valid(id_valid), .id_pc(id_pc), .id_instr(unused_id_instr),
        .id_illegal(illegal), .id_rs1(id_rs1), .id_rs2(id_rs2),
        .ex_valid(ex_valid), .ex_pc(ex_pc), .ex_instr(ex_instr),
        .ex_rs1(ex_rs1), .ex_rs2(ex_rs2), .ex_rd(ex_rd),
        .ex_a(ex_a), .ex_b(ex_b), .ex_imm(ex_imm),
        .ex_alu_op(ex_alu_op), .ex_alu_src_imm(ex_alu_src_imm),
        .ex_reg_write(ex_reg_write), .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write), .ex_branch(ex_branch)
    );

    // Select register operands before ALU immediate selection. The comparator
    // and store-data path must see the same forwarded operands as the ALU.
    rv32_forwarding_unit forwarding (
        .ex_valid(ex_valid), .rs1(ex_rs1), .rs2(ex_rs2),
        .mem_valid(mem_valid), .mem_reg_write(mem_reg_write), .mem_read(mem_read),
        .mem_rd(mem_rd), .wb_we(wb_we), .wb_rd(wb_rd),
        .forward_a(select_a), .forward_b(select_b)
    );
    assign forward_a = FORWARDING ? select_a : 2'd0;
    assign forward_b = FORWARDING ? select_b : 2'd0;
    assign src_a = (forward_a == 2'd2) ? mem_result :
                   (forward_a == 2'd1) ? wb_data : ex_a;
    assign src_b = (forward_b == 2'd2) ? mem_result :
                   (forward_b == 2'd1) ? wb_data : ex_b;

    rv32_execute execute (
        .valid(ex_valid && !rst), .pc(ex_pc), .a(src_a), .b(src_b), .imm(ex_imm),
        .alu_op(ex_alu_op), .alu_src_imm(ex_alu_src_imm), .branch(ex_branch),
        .result(ex_result), .store_data(ex_store_data),
        .redirect(redirect), .target(target)
    );

    ex_mem_reg ex_mem (
        .clk(clk), .rst(rst), .ex_valid(ex_valid), .ex_pc(ex_pc),
        .ex_instr(ex_instr), .ex_result(ex_result), .ex_store_data(ex_store_data),
        .ex_rd(ex_rd), .ex_reg_write(ex_reg_write),
        .ex_mem_read(ex_mem_read), .ex_mem_write(ex_mem_write),
        .mem_valid(mem_valid), .mem_pc(mem_pc), .mem_instr(mem_instr),
        .mem_result(mem_result), .mem_store_data(mem_store_data),
        .mem_rd(mem_rd), .mem_reg_write(mem_reg_write),
        .mem_read(mem_read), .mem_write(mem_write)
    );

    assign dmem_re = !rst && mem_valid && mem_read;
    assign dmem_we = !rst && mem_valid && mem_write;
    assign dmem_addr = (dmem_re || dmem_we) ? mem_result : 32'd0;
    assign dmem_wdata = dmem_we ? mem_store_data : 32'd0;

    mem_wb_reg mem_wb (
        .clk(clk), .rst(rst), .mem_valid(mem_valid), .mem_pc(mem_pc),
        .mem_instr(mem_instr), .mem_result(mem_result), .dmem_rdata(dmem_rdata),
        .mem_rd(mem_rd), .mem_reg_write(mem_reg_write), .mem_read(mem_read),
        .wb_valid(wb_valid), .wb_pc(wb_pc), .wb_instr(wb_instr),
        .wb_data(wb_data), .wb_rd(wb_rd), .wb_reg_write(wb_reg_write)
    );
    assign retire_valid = wb_valid && !rst;
    assign wb_we = retire_valid && wb_reg_write && (wb_rd != 5'd0);
endmodule

`default_nettype wire

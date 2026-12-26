`timescale 1ns/1ps
`default_nettype none

// Drive memory responses, control inputs and writeback from the vector file.
// No decoder or register-file model is shared with the design.
module tb_frontend;
    reg clk, rst, stall, redirect, wb_we;
    reg [4:0] wb_rd;
    reg [31:0] instr, redirect_pc, wb_data;
    wire [31:0] pc, id_pc, id_instr, ex_pc, ex_instr, ex_a, ex_b, ex_imm;
    wire id_valid, id_illegal, ex_valid;
    wire [4:0] id_rs1, id_rs2, ex_rs1, ex_rs2, ex_rd;
    wire [3:0] ex_alu_op;
    wire ex_alu_src_imm, ex_reg_write, ex_mem_read, ex_mem_write;
    wire [1:0] ex_branch;
    integer vectors, trace, fields, cycle;

    rv32_frontend dut (
        .clk(clk), .rst(rst), .instr(instr),
        .stall(stall), .redirect(redirect), .redirect_pc(redirect_pc),
        .wb_we(wb_we), .wb_rd(wb_rd), .wb_data(wb_data),
        .pc(pc), .id_valid(id_valid), .id_illegal(id_illegal),
        .id_pc(id_pc), .id_instr(id_instr), .id_rs1(id_rs1), .id_rs2(id_rs2),
        .ex_valid(ex_valid), .ex_pc(ex_pc), .ex_instr(ex_instr),
        .ex_rs1(ex_rs1), .ex_rs2(ex_rs2), .ex_rd(ex_rd),
        .ex_a(ex_a), .ex_b(ex_b), .ex_imm(ex_imm),
        .ex_alu_op(ex_alu_op), .ex_alu_src_imm(ex_alu_src_imm),
        .ex_reg_write(ex_reg_write), .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write), .ex_branch(ex_branch)
    );

    initial begin
        clk = 0;
        cycle = 0;
        vectors = $fopen("sim/frontend_vectors.txt", "r");
        trace = $fopen("sim/frontend.csv", "w");
        if (vectors == 0 || trace == 0)
            $fatal(1, "Cannot open front-end vectors or trace");
        $fwrite(trace, "cycle,pc,id_valid,id_pc,id_instr,id_illegal,id_rs1,id_rs2,");
        $fwrite(trace, "ex_valid,ex_pc,ex_instr,ex_rs1,ex_rs2,ex_rd,ex_a,ex_b,ex_imm,");
        $fdisplay(trace, "ex_alu_op,ex_alu_src_imm,ex_reg_write,ex_mem_read,ex_mem_write,ex_branch");
        if ($test$plusargs("wave")) begin
            $dumpfile("sim/frontend.vcd");
            $dumpvars(0, tb_frontend);
        end
        while (!$feof(vectors)) begin
            fields = $fscanf(vectors, "%b %b %b %h %b %h %h %h\n",
                              rst, stall, redirect, redirect_pc, wb_we, wb_rd, wb_data, instr);
            if (fields == 8) begin
                #5 clk = 1;
                #1;
                $fwrite(trace, "%0d,%08h,%b,%08h,%08h,%b,%02h,%02h,",
                        cycle, pc, id_valid, id_pc, id_instr, id_illegal, id_rs1, id_rs2);
                $fwrite(trace, "%b,%08h,%08h,%02h,%02h,%02h,%08h,%08h,%08h,",
                        ex_valid, ex_pc, ex_instr, ex_rs1, ex_rs2, ex_rd, ex_a, ex_b, ex_imm);
                $fdisplay(trace, "%h,%b,%b,%b,%b,%h", ex_alu_op, ex_alu_src_imm,
                          ex_reg_write, ex_mem_read, ex_mem_write, ex_branch);
                cycle = cycle + 1;
                #4 clk = 0;
            end else if (!$feof(vectors)) begin
                $fatal(1, "Malformed vector at edge %0d", cycle);
            end
        end
        $fclose(vectors);
        $fclose(trace);
        $finish;
    end
endmodule

`default_nettype wire

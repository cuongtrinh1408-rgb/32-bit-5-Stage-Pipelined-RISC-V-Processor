`default_nettype none
// Check one edge of the real frontend, including both pipeline registers.
// Stall, redirect and WB may coincide. Decode legality is checked separately.
module control_properties (
    input  wire        clk, rst, stall, redirect, wb_we,
    input  wire [31:0] instr, redirect_pc, wb_data,
    input  wire [4:0]  wb_rd,
    output wire        ok
);
    wire [31:0] pc, id_pc, id_instr, ex_pc, ex_instr, ex_a, ex_b;
    wire [4:0] rs1, rs2;
    wire id_valid, illegal, ex_valid, ex_we, ex_load, ex_store;
    wire [1:0] ex_branch;
    rv32_frontend dut (
        .clk(clk), .rst(rst), .instr(instr), .pc(pc),
        .stall(stall), .redirect(redirect), .redirect_pc(redirect_pc),
        .wb_we(wb_we), .wb_rd(wb_rd), .wb_data(wb_data),
        .id_valid(id_valid), .id_pc(id_pc), .id_instr(id_instr),
        .id_illegal(illegal), .id_rs1(rs1), .id_rs2(rs2),
        .ex_valid(ex_valid), .ex_pc(ex_pc), .ex_instr(ex_instr),
        .ex_a(ex_a), .ex_b(ex_b), .ex_reg_write(ex_we),
        .ex_mem_read(ex_load), .ex_mem_write(ex_store), .ex_branch(ex_branch)
    );

    // Use the separately verified decoder as the legality contract at ID.
    wire unsupported;
    rv32_decode reference (.instr(id_instr), .illegal(unsupported));
    wire blocked = id_valid && unsupported;
    wire hold = stall || blocked;
    wire [64:0] slot = {id_valid, id_pc, id_instr};
    reg [31:0] next_pc, next_wb_data;
    reg [64:0] next_id, next_ex;
    reg bypass_a, bypass_b, zero_a, zero_b;
    always @(posedge clk) begin
        next_pc <= rst ? 0 : redirect ? redirect_pc : hold ? pc : pc + 32'd4;
        next_id <= (rst || redirect) ? {1'b0, 32'd0, 32'h13} :
                   hold ? slot : {1'b1, pc, instr};
        next_ex <= (rst || redirect || hold || !id_valid) ? 65'd0 : slot;
        next_wb_data <= wb_data;
        bypass_a <= wb_we && wb_rd != 0 && wb_rd == rs1;
        bypass_b <= wb_we && wb_rd != 0 && wb_rd == rs2;
        zero_a <= rs1 == 0;
        zero_b <= rs2 == 0;
    end

    wire no_effect = !ex_we && !ex_load && !ex_store && ex_branch == 0;
    wire operands = (!bypass_a || ex_a == next_wb_data) &&
                    (!bypass_b || ex_b == next_wb_data) &&
                    (!zero_a || ex_a == 0) && (!zero_b || ex_b == 0);
    assign ok = (illegal == (blocked && !rst && !redirect)) &&
                (pc == next_pc) && (slot == next_id) &&
                ({ex_valid, ex_pc, ex_instr} == next_ex) &&
                (ex_valid ? operands : no_effect);
endmodule
`default_nettype wire

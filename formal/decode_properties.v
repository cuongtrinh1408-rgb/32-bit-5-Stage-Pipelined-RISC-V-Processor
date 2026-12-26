`default_nettype none
// Check the combinational decoder against an instruction-mask table. The SAT
// solver varies the entire instruction, including operand and immediate bits.
module decode_properties (
    input  wire [31:0] instr,
    output wire        ok
);
    wire illegal, alu_src_imm, reg_write, mem_read, mem_write;
    wire [4:0] rs1, rs2, rd;
    wire [31:0] imm;
    wire [3:0] alu_op;
    wire [1:0] branch;
    rv32_decode dut (
        .instr(instr), .illegal(illegal), .rs1(rs1), .rs2(rs2), .rd(rd),
        .imm(imm), .alu_op(alu_op), .alu_src_imm(alu_src_imm),
        .reg_write(reg_write), .mem_read(mem_read), .mem_write(mem_write),
        .branch(branch)
    );

    wire [31:0] r = instr & 32'hfe00707f;
    wire [31:0] f = instr & 32'h0000707f;
    wire add_ = r == 32'h00000033;
    wire sub_ = r == 32'h40000033;
    wire sll_ = r == 32'h00001033;
    wire slt_ = r == 32'h00002033;
    wire sltu = r == 32'h00003033;
    wire xor_ = r == 32'h00004033;
    wire srl_ = r == 32'h00005033;
    wire sra_ = r == 32'h40005033;
    wire or_  = r == 32'h00006033;
    wire and_ = r == 32'h00007033;
    wire addi = f == 32'h00000013;
    wire lw   = f == 32'h00002003;
    wire sw   = f == 32'h00002023;
    wire beq  = f == 32'h00000063;
    wire bne  = f == 32'h00001063;
    wire rr = add_ || sub_ || sll_ || slt_ || sltu || xor_ || srl_ || sra_ || or_ || and_;
    wire write_op = rr || addi || lw;
    wire supported = write_op || sw || beq || bne;
    wire [3:0] op = (sub_ || beq || bne) ? 4'd8 :
                    sll_ ? 4'd1 : slt_ ? 4'd2 : sltu ? 4'd3 : xor_ ? 4'd4 :
                    srl_ ? 4'd5 : sra_ ? 4'd13 : or_ ? 4'd6 : and_ ? 4'd7 : 4'd0;
    wire signed [11:0] i_field = instr[31:20];
    wire signed [11:0] s_field = {instr[31:25], instr[11:7]};
    wire signed [11:0] b_half = {instr[31], instr[7], instr[30:25], instr[11:8]};
    wire signed [31:0] i_value = i_field;
    wire signed [31:0] s_value = s_field;
    wire signed [31:0] b_value = b_half;
    wire [31:0] displacement = (addi || lw) ? i_value : sw ? s_value :
                               (beq || bne) ? (b_value << 1) : 32'd0;

    assign ok = (illegal == !supported) && (alu_op == op) &&
                (imm == displacement) && (alu_src_imm == (addi || lw || sw)) &&
                (reg_write == (write_op && instr[11:7] != 0)) &&
                (mem_read == lw) && (mem_write == sw) && (branch == {bne, beq}) &&
                (rs1 == (supported ? instr[19:15] : 5'd0)) &&
                (rs2 == ((rr || sw || beq || bne) ? instr[24:20] : 5'd0)) &&
                (rd == (write_op ? instr[11:7] : 5'd0));
endmodule
`default_nettype wire

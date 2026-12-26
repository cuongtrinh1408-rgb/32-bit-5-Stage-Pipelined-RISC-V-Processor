`timescale 1ns/1ps
`default_nettype none

// Combinational decoder for the 15-instruction teaching subset.
// Unused register indices are zero so immediate bits cannot create hazards.
module rv32_decode (
    input  wire [31:0] instr,
    output wire        illegal,
    output wire [4:0]  rs1, rs2, rd,
    output wire [31:0] imm,
    output wire [3:0]  alu_op,
    output wire        alu_src_imm,
    output wire        reg_write, mem_read, mem_write,
    output wire [1:0]  branch
);
    localparam [1:0] BR_NONE = 2'd0, BR_EQ = 2'd1, BR_NE = 2'd2;
    localparam [3:0] ALU_ADD = 4'd0, ALU_SUB = 4'd8;
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    // funct7=0 covers ADD, SLL, SLT, SLTU, XOR, SRL, OR and AND.
    // Only SUB and SRA use funct7=0x20. Reject MUL and all other variants.
    wire base_r = (funct7 == 7'h00);
    wire sub_or_sra = (funct7 == 7'h20) && (funct3 == 3'b000 || funct3 == 3'b101);
    wire is_r    = (opcode == 7'h33) && (base_r || sub_or_sra);
    wire is_addi = (opcode == 7'h13) && (funct3 == 3'b000);
    wire is_lw   = (opcode == 7'h03) && (funct3 == 3'b010);
    wire is_sw   = (opcode == 7'h23) && (funct3 == 3'b010);
    wire is_beq  = (opcode == 7'h63) && (funct3 == 3'b000);
    wire is_bne  = (opcode == 7'h63) && (funct3 == 3'b001);
    wire is_branch = is_beq || is_bne;
    wire has_rd = is_r || is_addi || is_lw;

    wire [31:0] decoded_imm;
    rv32_imm_gen immediates (
        .opcode(opcode), .upper(instr[31:20]), .lower(instr[11:7]), .imm(decoded_imm)
    );

    assign illegal     = !(has_rd || is_sw || is_branch);
    assign rs1         = illegal ? 5'd0 : instr[19:15];
    assign rs2         = (is_r || is_sw || is_branch) ? instr[24:20] : 5'd0;
    assign rd          = has_rd ? instr[11:7] : 5'd0;
    assign imm         = illegal ? 32'd0 : decoded_imm;
    assign alu_op      = is_r ? {instr[30], funct3} : (is_branch ? ALU_SUB : ALU_ADD);
    assign alu_src_imm = is_addi || is_lw || is_sw;
    assign reg_write   = has_rd && (rd != 5'd0);
    assign mem_read    = is_lw;  // LW x0 still requests the load.
    assign mem_write   = is_sw;
    assign branch      = is_beq ? BR_EQ : (is_bne ? BR_NE : BR_NONE);
endmodule

`default_nettype wire

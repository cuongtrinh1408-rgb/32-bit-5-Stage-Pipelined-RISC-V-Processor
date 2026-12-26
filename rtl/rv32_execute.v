`timescale 1ns/1ps
`default_nettype none

module rv32_execute (
    input  wire        valid,
    input  wire [31:0] pc, a, b, imm,
    input  wire [3:0]  alu_op,
    input  wire        alu_src_imm,
    input  wire [1:0]  branch,
    output wire [31:0] result, store_data,
    output wire        redirect,
    output wire [31:0] target
);
    wire [31:0] rhs = alu_src_imm ? imm : b;
    rv32_alu alu (.a(a), .b(rhs), .op(alu_op), .result(result));

    // SW sends the immediate to the ALU but the original second source to MEM.
    assign store_data = b;
    // The branch carries its own PC. The immediate already counts bytes.
    assign target = pc + imm;
    assign redirect = valid && (((branch == 2'd1) && (a == b)) ||
                                ((branch == 2'd2) && (a != b)));
endmodule

`default_nettype wire

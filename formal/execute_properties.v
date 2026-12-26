`default_nettype none

// A reference expression for each operation. The signed comparison biases
// unsigned keys at bit 31. Arithmetic shift uses an explicit 64-bit extension.
module execute_properties (
    input wire [31:0] a, b, imm, pc,
    input wire [3:0] op,
    input wire [1:0] branch,
    input wire use_imm, valid,
    output wire ok
);
    wire [31:0] result, store, target;
    wire redirect;
    rv32_execute dut (
        .valid(valid), .pc(pc), .a(a), .b(b), .imm(imm), .alu_op(op),
        .alu_src_imm(use_imm), .branch(branch), .result(result),
        .store_data(store), .redirect(redirect), .target(target)
    );
    wire [31:0] rhs = use_imm ? imm : b;
    wire [4:0] n = rhs[4:0];
    wire [63:0] arith = {{32{a[31]}},a} >> n;
    wire lt = (a ^ 32'h80000000) < (rhs ^ 32'h80000000);
    reg [31:0] expected;
    always @* begin
        case (op)
            0:  expected = a + rhs;
            1:  expected = a << n;
            2:  expected = lt ? 32'd1 : 32'd0;
            3:  expected = (a < rhs) ? 32'd1 : 32'd0;
            4:  expected = a ^ rhs;
            5:  expected = a >> n;
            6:  expected = a | rhs;
            7:  expected = a & rhs;
            8:  expected = a + (~rhs) + 32'd1;
            13: expected = arith[31:0];
            default: expected = 0;
        endcase
    end
    wire equal = !(|(a ^ b));
    wire take = valid && (branch == (equal ? 2'd1 : 2'd2));
    assign ok = result == expected && store == b && redirect == take &&
                target == pc + imm;
endmodule

`default_nettype wire

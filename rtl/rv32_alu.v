`timescale 1ns/1ps
`default_nettype none

// Operation codes follow the decoder. Bit 3 distinguishes SUB and SRA.
module rv32_alu (
    input  wire [31:0] a, b,
    input  wire [3:0]  op,
    output reg  [31:0] result
);
    always @* begin
        case (op)
            4'h0: result = a + b;
            4'h8: result = a - b;
            4'h1: result = a << b[4:0];
            4'h5: result = a >> b[4:0];
            4'hd: result = $signed(a) >>> b[4:0];
            4'h2: result = {31'd0, $signed(a) < $signed(b)};
            4'h3: result = {31'd0, a < b};
            4'h4: result = a ^ b;
            4'h6: result = a | b;
            4'h7: result = a & b;
            default: result = 32'd0;
        endcase
    end
endmodule

`default_nettype wire

`timescale 1ns/1ps
`default_nettype none

// The bit ranges match the positions in the instruction. No immediate in this
// subset uses bits 19:12. B offsets are already in bytes when they reach EX.
module rv32_imm_gen (
    input  wire [6:0]   opcode,
    input  wire [31:20] upper,
    input  wire [11:7]  lower,
    output reg  [31:0]  imm
);
    always @* begin
        case (opcode)
            7'b0010011,
            7'b0000011: imm = {{20{upper[31]}}, upper};                    // I
            7'b0100011: imm = {{20{upper[31]}}, upper[31:25], lower};      // S
            7'b1100011: imm = {{20{upper[31]}}, lower[7], upper[30:25],
                               lower[11:8], 1'b0};                        // B
            default:    imm = 32'd0;                                       // R
        endcase
    end
endmodule

`default_nettype wire

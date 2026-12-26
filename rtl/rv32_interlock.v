`timescale 1ns/1ps
`default_nettype none

// Both modes use the same WB-to-ID register-file bypass. With forwarding,
// only an immediately preceding load requires a bubble. SW needs its store
// value in EX, so its second source participates in the load-use check.
module rv32_interlock #(
    parameter FORWARDING = 1'b1
) (
    input  wire       id_valid,
    input  wire [4:0] rs1, rs2,
    input  wire       ex_valid, ex_reg_write, ex_mem_read,
    input  wire [4:0] ex_rd,
    input  wire       mem_valid, mem_reg_write,
    input  wire [4:0] mem_rd,
    output wire       wait_for_data
);
    wire ex_hit = ex_valid && ex_reg_write && ex_rd != 0 &&
                  (ex_rd == rs1 || ex_rd == rs2);
    wire mem_hit = mem_valid && mem_reg_write && mem_rd != 0 &&
                   (mem_rd == rs1 || mem_rd == rs2);
    assign wait_for_data = id_valid && (FORWARDING ? (ex_hit && ex_mem_read)
                                                   : (ex_hit || mem_hit));
endmodule

`default_nettype wire

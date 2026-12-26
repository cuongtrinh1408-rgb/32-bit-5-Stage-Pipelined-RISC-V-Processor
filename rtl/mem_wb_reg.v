`timescale 1ns/1ps
`default_nettype none

// Sample the combinational load response at the end of MEM. Every valid
// instruction reaches WB, including stores, branches and writes targeting x0.
module mem_wb_reg (
    input  wire        clk, rst, mem_valid,
    input  wire [31:0] mem_pc, mem_instr, mem_result, dmem_rdata,
    input  wire [4:0]  mem_rd,
    input  wire        mem_read, mem_reg_write,
    output reg         wb_valid,
    output reg  [31:0] wb_pc, wb_instr, wb_data,
    output reg  [4:0]  wb_rd,
    output reg         wb_reg_write
);
    always @(posedge clk) begin
        if (rst || !mem_valid) begin
            wb_valid     <= 1'b0;
            wb_pc        <= 32'd0;
            wb_instr     <= 32'd0;
            wb_data      <= 32'd0;
            wb_rd        <= 5'd0;
            wb_reg_write <= 1'b0;
        end else begin
            wb_valid     <= 1'b1;
            wb_pc        <= mem_pc;
            wb_instr     <= mem_instr;
            wb_data      <= mem_read ? dmem_rdata : mem_result;
            wb_rd        <= mem_rd;
            wb_reg_write <= mem_reg_write;
        end
    end
endmodule

`default_nettype wire

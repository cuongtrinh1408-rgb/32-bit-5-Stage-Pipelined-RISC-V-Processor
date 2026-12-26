`timescale 1ns/1ps
`default_nettype none

// A redirect clears younger slots only. The branch itself enters MEM.
module ex_mem_reg (
    input  wire        clk, rst, ex_valid,
    input  wire [31:0] ex_pc, ex_instr, ex_result, ex_store_data,
    input  wire [4:0]  ex_rd,
    input  wire        ex_reg_write, ex_mem_read, ex_mem_write,
    output reg         mem_valid,
    output reg  [31:0] mem_pc, mem_instr, mem_result, mem_store_data,
    output reg  [4:0]  mem_rd,
    output reg         mem_reg_write, mem_read, mem_write
);
    always @(posedge clk) begin
        if (rst || !ex_valid) begin
            mem_valid      <= 1'b0;
            mem_pc         <= 32'd0;
            mem_instr      <= 32'd0;
            mem_result     <= 32'd0;
            mem_store_data <= 32'd0;
            mem_rd         <= 5'd0;
            mem_reg_write  <= 1'b0;
            mem_read       <= 1'b0;
            mem_write      <= 1'b0;
        end else begin
            mem_valid      <= 1'b1;
            mem_pc         <= ex_pc;
            mem_instr      <= ex_instr;
            mem_result     <= ex_result;
            mem_store_data <= ex_store_data;
            mem_rd         <= ex_rd;
            mem_reg_write  <= ex_reg_write;
            mem_read       <= ex_mem_read;
            mem_write      <= ex_mem_write;
        end
    end
endmodule

`default_nettype wire

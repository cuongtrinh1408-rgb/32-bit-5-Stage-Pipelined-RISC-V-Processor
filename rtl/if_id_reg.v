`timescale 1ns/1ps
`default_nettype none

// A stall preserves the entire instruction slot. A flush discards it.
// A fetched NOP is valid. A bubble is invalid even when its bits encode NOP.
module if_id_reg (
    input  wire        clk,
    input  wire        rst,
    input  wire        flush,
    input  wire        stall,
    input  wire [31:0] pc,
    input  wire [31:0] instr,
    output reg         id_valid,
    output reg  [31:0] id_pc,
    output reg  [31:0] id_instr
);
    localparam [31:0] NOP = 32'h0000_0013; // addi x0,x0,0

    always @(posedge clk) begin
        if (rst || flush) begin
            id_valid <= 1'b0;
            id_pc    <= 32'd0;
            id_instr <= NOP;
        end else if (!stall) begin
            id_valid <= 1'b1;
            id_pc    <= pc;
            id_instr <= instr;
        end
    end
endmodule

`default_nettype wire

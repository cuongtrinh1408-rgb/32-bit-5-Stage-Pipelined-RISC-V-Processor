`timescale 1ns/1ps
`default_nettype none

// The instruction memory supplies instr combinationally for the current byte PC.
// redirect_pc is a resolved, word-aligned byte address from the execute stage.
module rv32_fetch (
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] instr,
    input  wire        stall,
    input  wire        redirect,
    input  wire [31:0] redirect_pc,
    output reg  [31:0] pc,
    output wire        id_valid,
    output wire [31:0] id_pc,
    output wire [31:0] id_instr
);
    // An older branch takes priority over a younger instruction's stall.
    always @(posedge clk) begin
        if (rst)
            pc <= 32'd0;
        else if (redirect)
            pc <= redirect_pc;
        else if (!stall)
            pc <= pc + 32'd4;
    end

    if_id_reg if_id (
        .clk(clk), .rst(rst), .flush(redirect), .stall(stall),
        .pc(pc), .instr(instr),
        .id_valid(id_valid), .id_pc(id_pc), .id_instr(id_instr)
    );
endmodule

`default_nettype wire

`timescale 1ns/1ps
`default_nettype none

// Select each source independently. A newer EX/MEM writer takes priority
// over MEM/WB. A load in EX/MEM holds an address, never a usable result.
module rv32_forwarding_unit (
    input  wire       ex_valid,
    input  wire [4:0] rs1, rs2,
    input  wire       mem_valid, mem_reg_write, mem_read,
    input  wire [4:0] mem_rd,
    input  wire       wb_we,
    input  wire [4:0] wb_rd,
    output wire [1:0] forward_a, forward_b
);
    localparam [1:0] FROM_ID = 2'd0, FROM_WB = 2'd1, FROM_MEM = 2'd2;

    // All dependencies are explicit function arguments for combinational
    // simulation. x0 and unused source fields always keep the ID/EX value.
    function [1:0] select_source;
        input [4:0] src;
        input       active;
        input       mem_writes;
        input [4:0] mem_dest;
        input       is_load;
        input       wb_writes;
        input [4:0] wb_dest;
        begin
            if (!active || src == 0)
                select_source = FROM_ID;
            else if (mem_writes && mem_dest == src)
                // A load match must be prevented by the ID interlock. Do not
                // fall through to an older writeback for the same register.
                select_source = is_load ? FROM_ID : FROM_MEM;
            else if (wb_writes && wb_dest == src)
                select_source = FROM_WB;
            else
                select_source = FROM_ID;
        end
    endfunction

    wire mem_writes_rd = mem_valid && mem_reg_write;
    assign forward_a = select_source(rs1, ex_valid, mem_writes_rd, mem_rd, mem_read, wb_we, wb_rd);
    assign forward_b = select_source(rs2, ex_valid, mem_writes_rd, mem_rd, mem_read, wb_we, wb_rd);
endmodule

`default_nettype wire

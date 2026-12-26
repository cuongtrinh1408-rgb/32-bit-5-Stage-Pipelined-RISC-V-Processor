`timescale 1ns/1ps
`default_nettype none

// Two combinational reads and one synchronous write. The WB input must already
// be qualified by the retiring instruction's valid and write-enable signals.
module rv32_regfile (
    input  wire        clk, rst,
    input  wire        wb_we,
    input  wire [4:0]  wb_rd,
    input  wire [31:0] wb_data,
    input  wire [4:0]  rs1, rs2,
    output wire [31:0] rdata1, rdata2
);
    reg [31:0] registers [0:31];
    wire write = wb_we && !rst && (wb_rd != 5'd0);
    integer i;

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 32; i = i + 1)
                registers[i] <= 32'd0;
        end else if (write) begin
            registers[wb_rd] <= wb_data;
        end
    end

    // A producer in WB and consumer in ID can share a rising edge.
    // Explicit bypass ensures ID/EX captures the new value on that edge.
    assign rdata1 = (rs1 == 0) ? 32'd0 :
                    (write && wb_rd == rs1) ? wb_data : registers[rs1];
    assign rdata2 = (rs2 == 0) ? 32'd0 :
                    (write && wb_rd == rs2) ? wb_data : registers[rs2];
endmodule

`default_nettype wire

`timescale 1ns/1ps
`default_nettype none

// A simulation-only view of tests/priority.hex. The regression in
// scripts/check_suite.py separately mutates the RTL in a temporary directory.
module priority_demo;
    reg clk = 0, rst = 1;
    reg [31:0] rom [0:3];
    wire [31:0] good_pc, fault_pc;
    wire [31:0] good_instr  = good_pc  < 16 ? rom[good_pc[3:2]]  : 32'd0;
    wire [31:0] fault_instr = fault_pc < 16 ? rom[fault_pc[3:2]] : 32'd0;

    rv32_pipeline good (.clk(clk), .rst(rst), .pc(good_pc),
                        .instr(good_instr), .dmem_rdata(32'd0));
    rv32_pipeline fault (.clk(clk), .rst(rst), .pc(fault_pc),
                         .instr(fault_instr), .dmem_rdata(32'd0));

    // Give WB priority only when it competes with an EX/MEM result.
    // Neither the operand data nor the register writes are forced.
    wire [1:0] older_a = fault.select_a == 2 && fault.wb_we &&
                         fault.wb_rd == fault.ex_rs1 ? 2'd1 : fault.select_a;
    wire [1:0] older_b = fault.select_b == 2 && fault.wb_we &&
                         fault.wb_rd == fault.ex_rs2 ? 2'd1 : fault.select_b;
    wire [31:0] good_x2  = good.frontend.rf.registers[2];
    wire [31:0] fault_x2 = fault.frontend.rf.registers[2];

    integer trace, cycle;
    always #5 clk = ~clk;
    initial begin
        $readmemh("tests/priority.hex", rom);
        force fault.forward_a = older_a;
        force fault.forward_b = older_b;
        $dumpfile("sim/priority.vcd");
        $dumpvars(1, priority_demo, good, fault);
        @(negedge clk);
        rst = 0;
        // Use the same pre-edge sample time as tb_pipeline.v. The Makefile
        // checks this against the separate mutation test, including both muxes.
        trace = $fopen("sim/priority_demo.csv", "w");
        if (!trace) $fatal(1, "Cannot open the demo trace");
        $fwrite(trace, "cycle,good_sel_a,bad_sel_a,good_sel_b,bad_sel_b,");
        $fwrite(trace, "good_ex_result,bad_ex_result,good_wb_rd,bad_wb_rd,");
        $fdisplay(trace, "good_wb_data,bad_wb_data");
        for (cycle = 1; cycle <= 8; cycle = cycle + 1) begin
            #4;
            $fdisplay(trace, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                      cycle, good.forward_a, fault.forward_a, good.forward_b, fault.forward_b,
                      good.ex_result, fault.ex_result, good.wb_rd, fault.wb_rd,
                      good.wb_data, fault.wb_data);
            @(negedge clk);
            if (cycle == 7 && (good_x2 !== 26 || fault_x2 !== 18))
                $fatal(1, "Expected two different writes to x2");
            if (cycle == 8 && (good_x2 !== 0 || fault_x2 !== 0))
                $fatal(1, "The last ADDI must clear x2 in both cores");
        end
        $fclose(trace);
        #5 $finish;
    end
endmodule
`default_nettype wire

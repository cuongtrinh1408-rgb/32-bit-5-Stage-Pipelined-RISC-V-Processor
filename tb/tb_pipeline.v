`timescale 1ns/1ps
`default_nettype none

// The only inputs to the core are reset, clock and two read ports. A zero
// word beyond each program blocks decode while all older instructions drain.
module tb_pipeline #(
    parameter FORWARDING = 1'b1
);
    reg clk, rst;
    reg [31:0] imem [0:255];
    reg [31:0] dmem [0:255];
    wire [31:0] pc, id_pc, dmem_addr, dmem_wdata, wb_pc, wb_instr, wb_data;
    wire [4:0] wb_rd;
    wire illegal, dmem_re, dmem_we, retire_valid, wb_we;
    wire [31:0] instr = imem[pc[9:2]];
    wire [31:0] dmem_rdata = dmem_re ? dmem[dmem_addr[9:2]] : 32'd0;
    integer images, trace, state_file, length, fields, i, test_id, cycle;
    reg done;

    rv32_pipeline #(.FORWARDING(FORWARDING)) dut (
        .clk(clk), .rst(rst), .instr(instr), .dmem_rdata(dmem_rdata),
        .pc(pc), .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata),
        .dmem_re(dmem_re), .dmem_we(dmem_we), .illegal(illegal), .id_pc(id_pc),
        .retire_valid(retire_valid), .wb_pc(wb_pc), .wb_instr(wb_instr),
        .wb_we(wb_we), .wb_rd(wb_rd), .wb_data(wb_data)
    );

    always @(posedge clk) begin
        if (dmem_we)
            dmem[dmem_addr[9:2]] <= dmem_wdata;
    end

    // Record the slots and side effects that will be consumed at this edge.
    task sample;
        begin
            $fwrite(trace, "%0d,%0d,%08h,%b,%08h,%b,%b,%b,",
                    test_id, cycle, pc, dut.id_valid, id_pc, illegal, dut.stall, dut.redirect);
            $fwrite(trace, "%b,%08h,%08h,%08h,%b,%08h,%b,%b,%08h,%08h,%08h,",
                    dut.ex_valid, dut.ex_pc, dut.ex_result, dut.target,
                    dut.mem_valid, dut.mem_pc, dmem_re, dmem_we, dmem_addr, dmem_wdata, dmem_rdata);
            $fwrite(trace, "%b,%08h,%08h,%b,%02h,%08h,",
                    retire_valid, wb_pc, wb_instr, wb_we, wb_rd, wb_data);
            $fdisplay(trace, "%h,%h,%08h,%08h", dut.forward_a, dut.forward_b,
                      dut.src_a, dut.src_b);
        end
    endtask

    initial begin
        clk = 0;
        rst = 1;
        test_id = 0;
        images = $fopen("sim/programs.txt", "r");
        if (FORWARDING) begin
            trace = $fopen("sim/pipeline.csv", "w");
            state_file = $fopen("sim/state.csv", "w");
        end else begin
            trace = $fopen("sim/baseline.csv", "w");
            state_file = $fopen("sim/basestate.csv", "w");
        end
        if (images == 0 || trace == 0 || state_file == 0)
            $fatal(1, "Cannot open program images or trace files");
        $fwrite(trace, "test,cycle,pc,id_valid,id_pc,illegal,stall,redirect,");
        $fwrite(trace, "ex_valid,ex_pc,ex_result,target,mem_valid,mem_pc,");
        $fwrite(trace, "re,we,addr,wdata,rdata,retire,wb_pc,wb_instr,wb_we,wb_rd,wb_data,");
        $fdisplay(trace, "forward_a,forward_b,src_a,src_b");
        if ($test$plusargs("wave")) begin
            if (FORWARDING) $dumpfile("sim/pipeline.vcd");
            else            $dumpfile("sim/baseline.vcd");
            $dumpvars(1, tb_pipeline);
            $dumpvars(1, dut);
        end
        while (!$feof(images)) begin
            fields = $fscanf(images, "%d\n", length);
            if (fields == 1) begin
                if (length <= 0 || length > 254)
                    $fatal(1, "Invalid program size");
                rst = 1;
                for (i = 0; i < 256; i = i + 1) begin
                    imem[i] = 32'd0;
                    dmem[i] = 32'd0;
                end
                for (i = 0; i < length; i = i + 1) begin
                    fields = $fscanf(images, "%h\n", imem[i]);
                    if (fields != 1) $fatal(1, "Truncated program image");
                end
                #5 clk = 1;
                #5 clk = 0;
                rst = 0;
                cycle = 0;
                done = 0;
                while (!done && cycle < 2048) begin
                    #4;
                    if (pc[31:10] !== 0 || pc[1:0] !== 0)
                        $fatal(1, "Invalid instruction address %h", pc);
                    if ((dmem_we || dmem_re) &&
                        (dmem_addr[31:10] !== 0 || dmem_addr[1:0] !== 0))
                        $fatal(1, "Invalid data address %h", dmem_addr);
                    if (illegal && !dut.ex_valid && !dut.mem_valid && !retire_valid) begin
                        if (id_pc !== length * 4 || dmem_we || dmem_re || wb_we)
                            $fatal(1, "Unexpected stop in test %0d at %h", test_id, id_pc);
                        done = 1;
                    end else begin
                        cycle = cycle + 1;
                        sample();
                    end
                    #1 clk = 1;
                    #5 clk = 0;
                end
                if (!done) $fatal(1, "Timeout in test %0d", test_id);
                $fwrite(state_file, "%0d", test_id);
                for (i = 0; i < 32; i = i + 1)
                    $fwrite(state_file, ",%08h", dut.frontend.rf.registers[i]);
                for (i = 0; i < 256; i = i + 1)
                    $fwrite(state_file, ",%08h", dmem[i]);
                $fdisplay(state_file, "");
                test_id = test_id + 1;
            end else if (!$feof(images)) begin
                $fatal(1, "Invalid program header");
            end
        end
        $fclose(images);
        $fclose(trace);
        $fclose(state_file);
        $finish;
    end
endmodule
`default_nettype wire

`timescale 1ns/1ps
`default_nettype none

// Python writes one row of control inputs per edge and checks the output trace.
// This bench never computes the expected next PC or interprets instructions.
module tb_fetch;
    reg         clk, rst, stall, redirect;
    reg  [31:0] redirect_pc, stimulus_word;
    reg         use_rom;
    reg  [31:0] rom [0:7];
    wire [31:0] pc, id_pc, id_instr;
    wire        id_valid;
    wire [31:0] instr = use_rom ? rom[pc[4:2]] : stimulus_word;
    integer vectors, trace, fields, cycle;

    rv32_fetch dut (
        .clk(clk), .rst(rst), .instr(instr), .stall(stall),
        .redirect(redirect), .redirect_pc(redirect_pc),
        .pc(pc), .id_valid(id_valid), .id_pc(id_pc), .id_instr(id_instr)
    );

    initial begin
        clk = 0;
        cycle = 0;
        $readmemh("tests/redirect.hex", rom);
        vectors = $fopen("sim/vectors.txt", "r");
        if ($test$plusargs("mutant"))
            trace = $fopen("sim/mutation.csv", "w");
        else
            trace = $fopen("sim/trace.csv", "w");
        if (vectors == 0 || trace == 0)
            $fatal(1, "Cannot open sim/vectors.txt or sim/trace.csv");
        $fdisplay(trace, "cycle,pc,id_valid,id_pc,id_instr");
        if ($test$plusargs("wave")) begin
            $dumpfile("sim/fetch.vcd");
            $dumpvars(0, tb_fetch);
        end

        while (!$feof(vectors)) begin
            fields = $fscanf(vectors, "%b %b %b %h %b %h\n",
                             rst, stall, redirect, redirect_pc, use_rom, stimulus_word);
            if (fields == 6) begin
                // Never allow truncating the address to alias a bad PC into the ROM.
                if (use_rom && !rst && ((pc[31:5] !== 0) || (pc[1:0] !== 0)))
                    $fatal(1, "Invalid fetch address %08h at edge %0d", pc, cycle);
                #5 clk = 1;
                #1; // Observe nonblocking assignments after the rising edge.
                $fdisplay(trace, "%0d,%08h,%b,%08h,%08h",
                          cycle, pc, id_valid, id_pc, id_instr);
                cycle = cycle + 1;
                #4 clk = 0;
            end else if (!$feof(vectors)) begin
                $fatal(1, "Malformed vector at edge %0d", cycle);
            end
        end
        $fclose(vectors);
        $fclose(trace);
        $finish;
    end
endmodule

`default_nettype wire

`timescale 1ns/1ps
`default_nettype none

// Same core, instruction images, memory behavior and reset as the default run.
module tb_baseline;
    tb_pipeline #(.FORWARDING(1'b0)) baseline();
endmodule

`default_nettype wire

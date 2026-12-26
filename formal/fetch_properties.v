`default_nettype none
// One-step transition contract. The state before the checked edge is arbitrary.
module fetch_properties (
    input  wire        clk, rst, stall, redirect,
    input  wire [31:0] redirect_pc, instr,
    output wire        ok
);
    wire [31:0] pc, id_pc, id_instr;
    wire id_valid;
    rv32_fetch dut (
        .clk(clk), .rst(rst), .instr(instr), .stall(stall),
        .redirect(redirect), .redirect_pc(redirect_pc),
        .pc(pc), .id_valid(id_valid), .id_pc(id_pc), .id_instr(id_instr)
    );

    reg was_reset, was_stalled, was_redirected;
    reg [31:0] old_pc, old_instr, old_target;
    reg [64:0] old_slot;
    wire [64:0] slot = {id_valid, id_pc, id_instr};
    always @(posedge clk) begin
        was_reset      <= rst;
        was_stalled    <= stall;
        was_redirected <= redirect;
        old_target     <= redirect_pc;
        old_pc         <= pc;
        old_instr      <= instr;
        old_slot       <= slot;
    end

    wire empty = (slot == {1'b0, 32'd0, 32'h0000_0013});
    wire reset_ok    = !was_reset || (pc == 0 && empty);
    wire redirect_ok = was_reset || !was_redirected || (pc == old_target && empty);
    wire hold_ok     = was_reset || was_redirected || !was_stalled ||
                       (pc == old_pc && slot == old_slot);
    wire capture_ok  = was_reset || was_redirected || was_stalled ||
                       (pc == old_pc + 32'd4 && slot == {1'b1, old_pc, old_instr});
    assign ok = reset_ok && redirect_ok && hold_ok && capture_ok;
endmodule
`default_nettype wire

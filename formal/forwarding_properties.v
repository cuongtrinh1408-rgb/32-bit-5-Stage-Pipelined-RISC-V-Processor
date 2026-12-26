`default_nettype none

// Compare the encoded selections with independent, one-hot predicates.
// The youngest producer owns the match, including a load whose data is pending.
module forwarding_properties (
    input wire [4:0] id_a, id_b, ex_a, ex_b, ex_rd, mem_rd, wb_rd,
    input wire id_valid, ex_valid, ex_we, ex_load,
    input wire mem_valid, mem_we, mem_load, wb_we,
    output wire ok
);
    wire [1:0] sel_a, sel_b;
    wire stop, base_stop;
    rv32_forwarding_unit unit (
        .ex_valid(ex_valid), .rs1(ex_a), .rs2(ex_b),
        .mem_valid(mem_valid), .mem_reg_write(mem_we), .mem_read(mem_load),
        .mem_rd(mem_rd), .wb_we(wb_we), .wb_rd(wb_rd),
        .forward_a(sel_a), .forward_b(sel_b)
    );

    rv32_interlock #(.FORWARDING(1'b1)) hazard (
        .id_valid(id_valid), .rs1(id_a), .rs2(id_b),
        .ex_valid(ex_valid), .ex_reg_write(ex_we), .ex_mem_read(ex_load), .ex_rd(ex_rd),
        .mem_valid(mem_valid), .mem_reg_write(mem_we), .mem_rd(mem_rd),
        .wait_for_data(stop)
    );
    rv32_interlock #(.FORWARDING(1'b0)) baseline (
        .id_valid(id_valid), .rs1(id_a), .rs2(id_b),
        .ex_valid(ex_valid), .ex_reg_write(ex_we), .ex_mem_read(ex_load), .ex_rd(ex_rd),
        .mem_valid(mem_valid), .mem_reg_write(mem_we), .mem_rd(mem_rd),
        .wait_for_data(base_stop)
    );

    wire writes_m = mem_valid && mem_we && (mem_rd != 0);
    wire writes_w = wb_we && (wb_rd != 0);
    wire ma = ex_valid && writes_m && mem_rd == ex_a;
    wire mb = ex_valid && writes_m && mem_rd == ex_b;
    wire wa = ex_valid && writes_w && wb_rd == ex_a;
    wire wb = ex_valid && writes_w && wb_rd == ex_b;
    wire match_ex = ex_we && ex_valid && (ex_rd != 0);
    wire needs_ex = id_valid && match_ex && (id_a == ex_rd || id_b == ex_rd);
    wire needs_mem = id_valid && writes_m && (id_a == mem_rd || id_b == mem_rd);

    assign ok = (sel_a == {ma && !mem_load, wa && !ma}) &&
                (sel_b == {mb && !mem_load, wb && !mb}) &&
                (stop == (ex_load && needs_ex)) &&
                (base_stop == (needs_ex || needs_mem)) &&
                (!stop || base_stop);
endmodule

`default_nettype wire

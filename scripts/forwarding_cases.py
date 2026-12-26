"""Extra directed checks kept separate from the original 16-program benchmark."""
from check_frontend import ins


def forwarding_cases():
    # Each entry specifies the exact number of load-use stalls with forwarding.
    tests = [
        ("newest_writer", 0, [
            ins("ADDI", rd=1, imm=9), ins("ADDI", 1, rd=1, imm=4),
            ins("ADD", 1, 1, 2)]),  # Both MEM and WB match. x2 must be 26.
        ("mixed_sources", 0, [
            ins("ADDI", rd=3, imm=8), ins("ADDI", rd=4, imm=4),
            ins("SUB", 4, 3, 5)]),  # A from MEM, B from WB.
        ("store_base_and_data", 0, [
            ins("ADDI", rd=8, imm=64), ins("ADDI", rd=7, imm=73),
            ins("SW", 8, 7, imm=-4), ins("LW", 8, rd=6, imm=-4)]),
        ("load_to_store", 1, [
            ins("ADDI", rd=3, imm=29), ins("SW", 0, 3),
            ins("LW", rd=2), ins("SW", 0, 2, imm=4), ins("LW", rd=7, imm=4)]),
        ("load_to_branch", 1, [
            ins("ADDI", rd=3, imm=1), ins("SW", 0, 3), ins("LW", rd=2),
            ins("BEQ", 2, 3, imm=8), ins("SW", 0, 0), ins("LW", rd=4)]),
        ("load_shadows_alu", 1, [
            ins("ADDI", rd=1, imm=17), ins("SW", 0, 1), ins("ADDI", rd=2, imm=99),
            ins("LW", rd=2), ins("ADD", 2, 2, 4)]),  # x4 must be 34.
        ("x0_and_immediate", 0, [
            ins("LW", rd=5), ins("ADDI", 0, rd=2, imm=5),
            ins("LW", rd=0), ins("ADD", 0, 0, 3)]),
        ("branch_two_sources", 0, [
            ins("ADDI", rd=1, imm=9), ins("ADDI", rd=2, imm=7),
            ins("BNE", 1, 2, imm=12), ins("SW", 0, 1),
            ins("ADDI", rd=4, imm=-1), ins("ADDI", rd=4, imm=1)]),
    ]
    for name, stalls, ops in tests:
        yield name, [op.word for op in ops], stalls

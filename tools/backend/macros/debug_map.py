# Layout of the dump the debug unit sends. Mirrors debug_map.vh / the debug mux
# of processor.v, which only maps 0..77 (any other address reads 0xDEADBEEF).
DUMP_WORDS = 80
DMEM_WORDS = 32          # data memory words included in the dump

DUMP_REGS = 0            # x0..x31
DUMP_MEM = 32            # data memory, words 0..31
DUMP_PC = 64
DUMP_IF_ID_PC = 65
DUMP_IF_ID_INSTR = 66
DUMP_ID_EX_PC = 67
DUMP_ID_EX_RS1 = 68
DUMP_ID_EX_RS2 = 69
DUMP_ID_EX_IMM = 70
DUMP_ID_EX_CTRL = 71
DUMP_EX_MEM_ALU = 72
DUMP_EX_MEM_STORE = 73
DUMP_EX_MEM_CTRL = 74
DUMP_MEM_WB_ALU = 75
DUMP_MEM_WB_MEM = 76
DUMP_WB = 77
LATCH_BASE = DUMP_PC

# Packed control words as (field, low bit, width), see debug_map.vh:
# ID/EX : {19'd0, halt, is_jalr, jump, branch, mem_to_reg, reg_write, mem_write, mem_read, alu_src, alu_op}
ID_EX_CTRL_FIELDS = (("alu_op", 0, 3), ("alu_src", 3, 1), ("mem_read", 4, 1),
                     ("mem_write", 5, 1), ("reg_write", 6, 1), ("mem_to_reg", 7, 2),
                     ("branch", 9, 1), ("jump", 10, 1), ("is_jalr", 11, 1), ("halt", 12, 1))
# EX/MEM: {22'd0, rd, halt, mem_to_reg, reg_write, mem_write, mem_read}
EX_MEM_CTRL_FIELDS = (("mem_read", 0, 1), ("mem_write", 1, 1), ("reg_write", 2, 1),
                      ("mem_to_reg", 3, 2), ("halt", 5, 1), ("rd", 6, 5))

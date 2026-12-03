from backend.macros.opcodes import *
from backend.macros.names import *
from backend import pipeline_sim

R_OPS = {(0,0):"add",(0,32):"sub",(1,0):"sll",(2,0):"slt",(3,0):"sltu",(4,0):"xor",
         (5,0):"srl",(5,32):"sra",(6,0):"or",(7,0):"and"}
I_OPS = {0:"addi",2:"slti",3:"sltiu",4:"xori",6:"ori",7:"andi"}
L_OPS = {0:"lb",1:"lh",2:"lw",4:"lbu",5:"lhu"}

def disasm(word):
    if word == NOP: return "nop"

    op, rd, f3 = word & 0x7F, (word >> 7) & 31, (word >> 12) & 7
    rs1, rs2, f7 = (word >> 15) & 31, (word >> 20) & 31, word >> 25

    imm_i = pipeline_sim.s32(pipeline_sim.imm_gen(word, 0b0010011))
    sg = lambda o: pipeline_sim.s32(pipeline_sim.imm_gen(word, o))

    if op == OP_RTYPE:
        return f"{R_OPS.get((f3, f7), '?')} {rd}, {rs1}, {rs2}"
    if op == OP_ITYPE:
        if f3 in (1, 5):
            return f"{'srai' if f7 == 32 else ['slli','','','','','srli'][f3]} {rd}, {rs1}, {rs2}"
        return f"{I_OPS.get(f3, '?')} {rd}, {rs1}, {imm_i}"
    if op == OP_LOAD:
        return f"{L_OPS.get(f3, '?')} {rd}, {imm_i}({rs1})"
    if op == OP_STORE:
        return f"{['sb','sh','sw'][f3] if f3 < 3 else '?'} {rs2}, {sg(op)}({rs1})"
    if op == OP_BRANCH:
        return f"{'bne' if f3 & 1 else 'beq'} {rs1}, {rs2}, {sg(op):+d}"
    if op == OP_JAL:
        return f"jal {rd}, {sg(op):+d}"
    if op == OP_JALR:
        return f"jalr {rd}, {imm_i}({rs1})"
    if op == OP_LUI:
        return f"lui {rd}, 0x{word >> 12:x}"
    if op == OP_HALT:
        return "halt"
    return "nop*" if word == 0 else "?"

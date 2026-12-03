#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
============================================================================
 SIMULADOR FUNCIONAL DEL PIPELINE (modelo dorado / golden model)
============================================================================
 Replica EXACTAMENTE la semantica del processor.v:
 - 5 etapas con los mismos latches
 - forwarding EX/MEM y MEM/WB -> EX, y MEM/WB -> MEM (dato de store)
 - stall de 1 ciclo por load-use
 - branches y jalr resueltos en EX (penalty de 2)
 - jal resuelto en IF (sin penalty: el PC se redirige en el mismo ciclo del fetch)
 - HALT viaja hasta WB -> halt_done
 - bypass WB -> ID en el banco de registros

 Para que sirve?
 - Verificar programas ANTES de bajarlos a la FPGA.
 - Comparar ciclo a ciclo el estado real (dump de la FPGA) contra el estado
   esperado: si difieren, el bug esta en el hardware.

 Uso:
   python pipeline_sim.py programa.asm
   python pipeline_sim.py programa.asm --trace        # ciclo a ciclo
   python pipeline_sim.py programa.asm --max 500
============================================================================
"""

import sys
import copy
from backend import assembler
from backend.macros.opcodes import *

# bit masks
SHIFT = 0x1F
M32 = 0xFFFFFFFF


def s32(v):
    return v - (1 << 32) if v & 0x80000000 else v


def alu_exec(op, a, b):
    a &= M32
    b &= M32
    sh = b & SHIFT
    if op == ALU_ADD:    r = a + b
    elif op == ALU_SUB:  r = a - b
    elif op == ALU_AND:  r = a & b
    elif op == ALU_OR:   r = a | b
    elif op == ALU_XOR:  r = a ^ b
    elif op == ALU_SLL:  r = a << sh
    elif op == ALU_SRL:  r = a >> sh
    elif op == ALU_SRA:  r = s32(a) >> sh
    elif op == ALU_SLT:  r = 1 if s32(a) < s32(b) else 0
    elif op == ALU_SLTU: r = 1 if a < b else 0
    elif op == ALU_PASS_B: r = b
    else: r = 0
    return r & M32


def alu_control(alu_op, funct3, funct7_5):
    if alu_op == ALU_C_ADD: return ALU_ADD
    if alu_op == ALU_C_SUB: return ALU_SUB
    if alu_op == ALU_C_PASSB: return ALU_PASS_B
    table_r = {0: (ALU_SUB if funct7_5 else ALU_ADD), 1: ALU_SLL, 2: ALU_SLT,
               3: ALU_SLTU, 4: ALU_XOR,
               5: (ALU_SRA if funct7_5 else ALU_SRL), 6: ALU_OR, 7: ALU_AND}
    table_i = {0: ALU_ADD, 1: ALU_SLL, 2: ALU_SLT, 3: ALU_SLTU, 4: ALU_XOR,
               5: (ALU_SRA if funct7_5 else ALU_SRL), 6: ALU_OR, 7: ALU_AND}
    if alu_op == ALU_C_RTYPE: return table_r.get(funct3, ALU_ADD)
    if alu_op == ALU_C_ITYPE: return table_i.get(funct3, ALU_ADD)
    return ALU_ADD

BUBBLE = dict(alu_op=0, alu_src=0, mem_read=0, mem_write=0, reg_write=0,
              mem_to_reg=0, branch=0, jump=0, is_jalr=0, halt=0)

def control_signals(opcode):
    """Misma tabla que control_unit.v. Devuelve dict de senales."""
    s = copy.deepcopy(BUBBLE)
    if opcode == OP_RTYPE:   s.update(alu_op=2, reg_write=1)
    elif opcode == OP_ITYPE: s.update(alu_op=3, alu_src=1, reg_write=1)
    elif opcode == OP_LOAD: s.update(alu_op=0, alu_src=1, mem_read=1,
                                       reg_write=1, mem_to_reg=1)
    elif opcode == OP_STORE: s.update(alu_op=0, alu_src=1, mem_write=1)
    elif opcode == OP_BRANCH: s.update(alu_op=1, branch=1)
    elif opcode == OP_JAL: s.update(jump=1, reg_write=1, mem_to_reg=2)
    elif opcode == OP_JALR: s.update(alu_op=0, alu_src=1, jump=1, is_jalr=1,
                                       reg_write=1, mem_to_reg=2)
    elif opcode == OP_LUI: s.update(alu_op=4, alu_src=1, reg_write=1)
    elif opcode == OP_HALT:  s.update(halt=1)
    return s


def imm_gen(instr, opcode):
    def sext(v, bits):
        sign = 1 << (bits - 1)
        return (v ^ sign) - sign
    
    if opcode in (OP_ITYPE, OP_LOAD, OP_JALR):
        return sext((instr >> 20) & 0xFFF, 12) & M32
    
    if opcode == OP_STORE:
        v = ((instr >> 25) << 5) | ((instr >> 7) & 0x1F)
        return sext(v, 12) & M32
    
    if opcode == OP_BRANCH:
        v = (((instr >> 31) & 1) << 12) | (((instr >> 7) & 1) << 11) \
          | (((instr >> 25) & 0x3F) << 5) | (((instr >> 8) & 0xF) << 1)
        return sext(v, 13) & M32
    
    if opcode == OP_LUI:
        return instr & 0xFFFFF000
    
    if opcode == OP_JAL:
        v = (((instr >> 31) & 1) << 20) | (((instr >> 12) & 0xFF) << 12) \
          | (((instr >> 20) & 1) << 11) | (((instr >> 21) & 0x3FF) << 1)
        return sext(v, 21) & M32
    
    return 0


class Processor:
    """Replica ciclo a ciclo del processor.v (clock_enable siempre en 1)."""

    def __init__(self, program):
        self.imem = list(program) + [0] * (256 - len(program))
        self.dmem = bytearray(1024)
        self.regs = [0] * 32
        self.pc = 0
        self.if_id = dict(pc=0, pc4=0, instr=NOP)
        self.id_ex = dict(pc=0, pc4=0, rs1d=0, rs2d=0, imm=0, rs1=0, rs2=0,
                          rd=0, f3=0, f7=0, **copy.deepcopy(BUBBLE))
        self.ex_mem = dict(alu=0, rs2d=0, rs2=0, rd=0, pc=0, pc4=0, f3=0,
                           mem_read=0, mem_write=0, reg_write=0,
                           mem_to_reg=0, halt=0)
        self.mem_wb = dict(alu=0, mem=0, pc=0, pc4=0, rd=0,
                           reg_write=0, mem_to_reg=0, halt=0)
        self.cycles = 0

    # ----------------- un ciclo completo -----------------
    def step(self):
        mw, em, de, fi = self.mem_wb, self.ex_mem, self.id_ex, self.if_id

        # ===== WB (comb) =====
        wb_data = (mw["alu"] if mw["mem_to_reg"] == 0 else
                   mw["mem"] if mw["mem_to_reg"] == 1 else mw["pc4"])
        wb_rd, wb_we = mw["rd"], mw["reg_write"]

        # ===== MEM (comb): lectura de datos =====
        a = em["alu"] & M32
        mem_f3 = em["f3"]

        def rd8(i):  return self.dmem[i % 1024]
        def rd16(i): return rd8(i) | (rd8(i + 1) << 8)
        def rd32(i): return rd16(i) | (rd16(i + 2) << 16)

        v8, v16 = rd8(a), rd16(a)
        if mem_f3 == 0:   mem_data = (v8 | 0xFFFFFF00) if (v8 & 0x80) else v8    # lb
        elif mem_f3 == 1: mem_data = (v16 | 0xFFFF0000) if (v16 & 0x8000) else v16  # lh
        elif mem_f3 == 2: mem_data = rd32(a)                                     # lw
        elif mem_f3 == 4: mem_data = v8                                          # lbu
        elif mem_f3 == 5: mem_data = v16                                         # lhu
        else:             mem_data = rd32(a)

        # forwarding MEM/WB -> MEM (dato del store)
        store_fwd = wb_we and wb_rd != 0 and wb_rd == em["rs2"]
        store_data = wb_data if store_fwd else em["rs2d"]

        # ===== EX (comb) =====
        # EX/MEM solo tiene dato valido para ALU o PC+4 (jal/jalr). Para un
        # load el dato aparece en MEM y lo cubren el stall y MEM/WB.
        ex_mem_fwd = em["pc4"] if em["mem_to_reg"] == 2 else em["alu"]
        ex_mem_ok = em["reg_write"] and em["mem_to_reg"] != 1
        fa = 2 if (ex_mem_ok and em["rd"] != 0 and em["rd"] == de["rs1"]) \
            else 1 if (wb_we and wb_rd != 0 and wb_rd == de["rs1"]) else 0
        fb = 2 if (ex_mem_ok and em["rd"] != 0 and em["rd"] == de["rs2"]) \
            else 1 if (wb_we and wb_rd != 0 and wb_rd == de["rs2"]) else 0

        alu_a = ex_mem_fwd if fa == 2 else (wb_data if fa == 1 else de["rs1d"])
        b_pre = ex_mem_fwd if fb == 2 else (wb_data if fb == 1 else de["rs2d"])
        alu_b = de["imm"] if de["alu_src"] else b_pre

        op = alu_control(de["alu_op"], de["f3"], de["f7"])
        alu_result = alu_exec(op, alu_a, alu_b)
        zero = 1 if alu_result == 0 else 0

        take_branch = de["branch"] and ((not zero) if (de["f3"] & 1) else zero)
        # processor.v: pc_src = take_branch || id_ex_is_jalr (jal NO pasa por aqui)
        pc_src = 1 if (take_branch or de["is_jalr"]) else 0
        pc_imm_target = (de["pc"] + de["imm"]) & M32
        jump_target = (alu_result & ~1) & M32 if de["is_jalr"] else pc_imm_target

        # ===== ID (comb) =====
        instr = fi["instr"]
        opcode = instr & 0x7F
        rs1, rs2, rd = (instr >> 15) & 0x1F, (instr >> 20) & 0x1F, (instr >> 7) & 0x1F
        f3 = (instr >> 12) & 7
        f7 = (instr >> 30) & 1
        halt_in_id = (opcode == OP_HALT)
        # igual que processor.v: rs1 se usa en EX salvo jal/lui;
        # rs2 se usa en EX solo en R-type y branch (el dato del store
        # se usa en MEM y lo cubre el forwarding MEM/WB -> MEM)
        uses_rs1 = opcode in (OP_RTYPE, OP_ITYPE, OP_LOAD,
                              OP_STORE, OP_BRANCH, OP_JALR)
        uses_rs2 = opcode in (OP_RTYPE, OP_BRANCH)
        ctrl = copy.deepcopy(BUBBLE) if instr == NOP else control_signals(opcode)
        imm = imm_gen(instr, opcode)

        def rf_read(addr):
            if addr == 0:
                return 0
            if wb_we and wb_rd == addr:        # bypass WB -> ID
                return wb_data
            return self.regs[addr]

        id_rs1d, id_rs2d = rf_read(rs1), rf_read(rs2)

        # ===== hazard unit =====
        stall = (de["mem_read"] and de["rd"] != 0 and
                 ((uses_rs1 and de["rd"] == rs1) or
                  (uses_rs2 and de["rd"] == rs2)))

        # ===== IF (comb) =====
        if_instr = self.imem[(self.pc >> 2) & 0xFF]
        # jal se resuelve en IF (processor.v: `inconditional` / `jal_target`)
        jal_in_if = (if_instr & 0x7F) == OP_JAL
        jal_target = (self.pc + imm_gen(if_instr, OP_JAL)) & M32
        next_pc = (jump_target if pc_src else
                   jal_target if jal_in_if else (self.pc + 4) & M32)
        # Igual que en processor.v: un salto tomado manda sobre el freeze de HALT
        pc_enable = (not stall) and ((not halt_in_id) or pc_src)

        # ================= FLANCO DE CLOCK =================
        # WB: escribir registro
        if wb_we and wb_rd != 0:
            self.regs[wb_rd] = wb_data & M32
        # MEM: escribir memoria
        if em["mem_write"]:
            if mem_f3 == 0:
                self.dmem[a % 1024] = store_data & 0xFF
            elif mem_f3 == 1:
                self.dmem[a % 1024] = store_data & 0xFF
                self.dmem[(a + 1) % 1024] = (store_data >> 8) & 0xFF
            elif mem_f3 == 2:
                for i in range(4):
                    self.dmem[(a + i) % 1024] = (store_data >> (8 * i)) & 0xFF

        # latch MEM/WB
        self.mem_wb = dict(alu=em["alu"], mem=mem_data, pc=em["pc"],
                           pc4=em["pc4"], rd=em["rd"],
                           reg_write=em["reg_write"],
                           mem_to_reg=em["mem_to_reg"], halt=em["halt"])
        # latch EX/MEM
        self.ex_mem = dict(alu=alu_result, rs2d=b_pre, rs2=de["rs2"],
                           rd=de["rd"], pc=de["pc"], pc4=de["pc4"], f3=de["f3"],
                           mem_read=de["mem_read"],
                           mem_write=de["mem_write"],
                           reg_write=de["reg_write"],
                           mem_to_reg=de["mem_to_reg"], halt=de["halt"])
        # latch ID/EX
        if pc_src or stall:
            self.id_ex = dict(pc=0, pc4=0, rs1d=0, rs2d=0, imm=0, rs1=0,
                              rs2=0, rd=0, f3=0, f7=0, **copy.deepcopy(BUBBLE))
        else:
            self.id_ex = dict(pc=fi["pc"], pc4=fi["pc4"], rs1d=id_rs1d,
                              rs2d=id_rs2d, imm=imm, rs1=rs1, rs2=rs2, rd=rd,
                              f3=f3, f7=f7, **ctrl)
        # latch IF/ID
        if not stall:
            if pc_src or halt_in_id:
                self.if_id = dict(pc=0, pc4=0, instr=NOP)
            else:
                self.if_id = dict(pc=self.pc, pc4=(self.pc + 4) & M32,
                                  instr=if_instr)
        # PC
        if pc_enable:
            self.pc = next_pc

        self.cycles += 1
        return self.mem_wb["halt"]     # halt_done

    # ----------------- correr -----------------
    def run(self, max_cycles=10000, trace=False):
        while self.cycles < max_cycles:
            if trace:
                self.print_state()
            done = self.step()
            if done:
                if trace:
                    self.print_state()
                return True
        return False

    def print_state(self):
        print(f"--- ciclo {self.cycles} ---")
        print(f"  PC={self.pc:#010x}  IF/ID: pc={self.if_id["pc"]:#010x} instr={self.if_id['instr']:#010x}")
        print(f"  ID/EX: pc={self.id_ex["pc"]:#010x} rd={self.id_ex['rd']} ctrl[jmp={self.id_ex['jump']}"
              f" br={self.id_ex['branch']} mr={self.id_ex['mem_read']}"
              f" mw={self.id_ex['mem_write']} rw={self.id_ex['reg_write']}]")
        print(f"  EX/MEM: alu={self.ex_mem['alu']:#010x} rd={self.ex_mem['rd']}")
        print(f"  MEM/WB: rd={self.mem_wb['rd']} rw={self.mem_wb['reg_write']}"
              f" halt={self.mem_wb['halt']}")

    def dump_regs(self):
        for r in range(0, 32, 4):
            print("  " + "  ".join(
                f"x{i:<2}={self.regs[i]:#010x}" for i in range(r, r + 4)))

    def dump_mem(self, words=16):
        for w in range(words):
            v = int.from_bytes(self.dmem[w * 4:w * 4 + 4], "little")
            print(f"  [{w*4:>3}] = {v:#010x} ({s32(v)})")


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return
    trace = "--trace" in args
    max_c = 10000
    if "--max" in args:
        max_c = int(args[args.index("--max") + 1])
    src_file = args[0]

    with open(src_file, "r", encoding="utf-8") as f:
        words, labels, _ = assembler.assemble(f.read())

    print(f"programa: {len(words)} instrucciones")
    cpu = Processor(words)
    ok = cpu.run(max_cycles=max_c, trace=trace)
    if ok:
        print(f"HALT alcanzado en {cpu.cycles} ciclos")
    else:
        print(f"NO llego HALT en {max_c} ciclos (loop infinito? falta halt?)")
    print("\nREGISTROS:")
    cpu.dump_regs()
    print("\nMEMORIA:")
    cpu.dump_mem()


if __name__ == "__main__":
    main()
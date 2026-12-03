from backend.pipeline_sim import Processor, M32
from backend.macros.debug_map import *
from backend.bitfields import *

UNMAPPED = 0xDEADBEEF     # lo que devuelve processor.v para direcciones sin mapear


class SimLink:
    """Golden model with the same interface as debug_link.DebugLink.

    _dump() returns the SAME 80-word layout the FPGA sends (see debug_link /
    debug_map.vh), so the GUI cannot tell the two apart."""
    def __init__(self):
        self.prog = []
        self.halted = False
        self.cpu = None
        self.reset()

    def load_program(self, words):
        self.prog = list(words)
        self.reset()

    def reset(self):
        self.cpu = Processor(self.prog)
        self.halted = False

    def _dump(self):
        cpu = self.cpu
        fi, de, em, mw = cpu.if_id, cpu.id_ex, cpu.ex_mem, cpu.mem_wb
        w = [UNMAPPED] * DUMP_WORDS
        for i in range(32):
            w[DUMP_REGS + i] = cpu.regs[i] & M32
            w[DUMP_MEM + i] = int.from_bytes(cpu.dmem[i*4:i*4+4], "little")
        w[DUMP_PC] = cpu.pc
        w[DUMP_IF_ID_PC], w[DUMP_IF_ID_INSTR] = fi["pc"], fi["instr"]
        w[DUMP_ID_EX_PC] = de["pc"]
        w[DUMP_ID_EX_RS1], w[DUMP_ID_EX_RS2] = de["rs1d"], de["rs2d"]
        w[DUMP_ID_EX_IMM] = de["imm"]
        w[DUMP_ID_EX_CTRL] = pack(ID_EX_CTRL_FIELDS, de)
        w[DUMP_EX_MEM_ALU], w[DUMP_EX_MEM_STORE] = em["alu"], em["rs2d"]
        w[DUMP_EX_MEM_CTRL] = pack(EX_MEM_CTRL_FIELDS, em)
        w[DUMP_MEM_WB_ALU], w[DUMP_MEM_WB_MEM] = mw["alu"], mw["mem"]
        # dato final de WB: lo elige mem_to_reg de MEM/WB (no el de EX/MEM)
        w[DUMP_WB] = (mw["alu"] if mw["mem_to_reg"] == 0 else
                         mw["mem"] if mw["mem_to_reg"] == 1 else mw["pc4"]) & M32
        return w

    def step(self):
        if not self.halted:
            self.halted = bool(self.cpu.step())
        return self._dump()

    def run(self):
        while not self.halted and self.cpu.cycles < 20000:
            self.halted = bool(self.cpu.step())
        return self._dump()

    def dump(self):
        return self._dump()

    def close(self):
        pass
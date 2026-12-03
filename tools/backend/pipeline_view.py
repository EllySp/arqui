# -*- coding: utf-8 -*-
"""
Dump -> GUI model.

debug_link delivers 80 raw words. build() turns them into what the GUI draws:
one entry per latch the hardware reports (IF/ID, ID/EX, EX/MEM, MEM/WB) holding
every element of that latch, plus the PC register (the IF stage's input).

processor.v does not report everything, so some fields are rebuilt here and
flagged `derived` (the GUI draws them dimmed):
  * rs1/rs2/rd/funct3/funct7 of ID/EX and EX/MEM are bit fields of the
    instruction word -> read from the program the host assembled (looked up by PC).
  * EX/MEM and MEM/WB have no PC (and MEM/WB no control bits) in the dump.
    PipeTracker follows them cycle by cycle: what is in EX/MEM now was in ID/EX
    one cycle ago, and what is in MEM/WB now was in EX/MEM.
A latch the tracker cannot know (e.g. after "Run to halt") is shown as "?".
"""
from backend.dissasembler import disasm
from backend.macros.opcodes import *
from backend.macros.debug_map import *
from backend.bitfields import *

M32 = 0xFFFFFFFF
EMPTY = "empty"        # tracker slot: known bubble
UNKNOWN = None         # tracker slot: content not known

# ----------------------------------------------------------- String constants
ALU_OP_NAMES = {ALU_C_ADD: "add", ALU_C_SUB: "sub", ALU_C_RTYPE: "r-type",
                ALU_C_ITYPE: "i-type", ALU_C_PASSB: "pass b"}
MTR_NAMES = {0: "alu", 1: "mem", 2: "pc+4"}

ID_EX_FLAGS = ("alu_src", "mem_read", "mem_write", "reg_write",
               "branch", "jump", "is_jalr", "halt")
EX_MEM_FLAGS = ("mem_read", "mem_write", "reg_write", "halt")
MEM_WB_FLAGS = ("reg_write", "halt")


class PipeTracker:
    """Follows the PCs the hardware does not report (see module docstring)."""

    def __init__(self):
        self.clear()

    def clear(self):
        """Processor reset / program load: every latch is a bubble."""
        self.ex_mem_pc = EMPTY
        self.mem_wb_pc = EMPTY
        self.mem_wb_ctrl = unpack(EX_MEM_CTRL_FIELDS, 0)
        self.halted = False
        self._last_id_ex_pc = EMPTY
        self._last_ex_mem_ctrl = unpack(EX_MEM_CTRL_FIELDS, 0)

    def lose(self):
        """An unknown number of cycles ran: EX/MEM and MEM/WB unknown."""
        self.ex_mem_pc = self.mem_wb_pc = UNKNOWN
        self.mem_wb_ctrl = None
        self._last_id_ex_pc = UNKNOWN
        self._last_ex_mem_ctrl = None

    def advance(self):
        """Exactly one clock cycle passed: ID/EX -> EX/MEM -> MEM/WB."""
        if self._last_id_ex_pc is UNKNOWN or self._last_ex_mem_ctrl is None:
            self.lose()
            return
        self.mem_wb_pc = self.ex_mem_pc
        self.mem_wb_ctrl = self._last_ex_mem_ctrl
        self.ex_mem_pc = self._last_id_ex_pc

    def observe(self, id_ex_pc, ex_mem_ctrl):
        """Record the post-edge dump so the next advance() shifts it once."""
        self._last_id_ex_pc = id_ex_pc
        self._last_ex_mem_ctrl = ex_mem_ctrl
        if self.mem_wb_ctrl and self.mem_wb_ctrl.get("halt"):
            self.halted = True


def _field(label, kind, value, derived=False):
    """kind: pc/hex (always hex), val (follows hex/dec toggle), reg, n, txt."""
    if value is None:
        return [label, "txt", "?", derived]
    return [label, kind, value, derived]


def _stage(latch, text, bubble, fields, flags=(), pc=None, unknown=False):
    return dict(latch=latch, text=text, bubble=bubble, unknown=unknown,
                pc=None if bubble or unknown else pc,
                fields=fields, flags=list(flags))


def _flags(ctrl, names):
    return [n for n in names if ctrl and ctrl.get(n)]


def build(words, program, tracker):

    def at(pc):                                  # instruction word at a PC
        i = pc >> 2
        return program[i] if not pc & 3 and 0 <= i < len(program) else 0

    def pc4(pc, live):
        return (pc + 4) & M32 if live else 0

    # ---- PC register + the instruction being fetched -------------------
    pc = words[DUMP_PC]
    word = at(pc)
    pc_reg = _stage("PC", disasm(word) if word else None, not word, [
        _field("pc", "pc", pc),
        _field("pc+4", "pc", (pc + 4) & M32, True),
        _field("instr", "hex", word, True)], pc=pc)

    # ---- IF/ID latch ---------------------------------------------------
    pc_id, word_id = words[DUMP_IF_ID_PC], words[DUMP_IF_ID_INSTR]
    empty_id = word_id == 0 or (word_id == NOP and pc_id == 0 and at(0) != NOP)
    ifid = _stage("IF/ID", None if empty_id else disasm(word_id), empty_id, [
        _field("pc", "pc", pc_id),
        _field("pc+4", "pc", pc4(pc_id, not empty_id), True),
        _field("instr", "hex", word_id)], pc=pc_id)

    # ---- ID/EX latch (a bubble has all control bits at 0) --------------
    cw = words[DUMP_ID_EX_CTRL]
    cd = unpack(ID_EX_CTRL_FIELDS, cw)
    live_ex = cw != 0
    pc_ex = words[DUMP_ID_EX_PC]
    word_ex = at(pc_ex) if live_ex else 0
    idex = _stage("ID/EX", (disasm(word_ex) if word_ex else "?") if live_ex else None,
                      not live_ex, [
        _field("pc", "pc", pc_ex),
        _field("pc+4", "pc", pc4(pc_ex, live_ex), True),
        _field("rs1", "reg", (word_ex >> 15) & 31, True),
        _field("rs2", "reg", (word_ex >> 20) & 31, True),
        _field("rd", "reg", (word_ex >> 7) & 31, True),
        _field("rs1 data", "val", words[DUMP_ID_EX_RS1]),
        _field("rs2 data", "val", words[DUMP_ID_EX_RS2]),
        _field("imm", "val", words[DUMP_ID_EX_IMM]),
        _field("funct3", "n", (word_ex >> 12) & 7, True),
        _field("funct7[5]", "n", (word_ex >> 30) & 1, True),
        _field("alu_op", "txt", ALU_OP_NAMES.get(cd["alu_op"], cd["alu_op"])),
        _field("mem_to_reg", "txt", MTR_NAMES.get(cd["mem_to_reg"], cd["mem_to_reg"]))],
        flags=_flags(cd, ID_EX_FLAGS), pc=pc_ex)

    # ---- EX/MEM latch -------------------------------------------------
    ce = unpack(EX_MEM_CTRL_FIELDS, words[DUMP_EX_MEM_CTRL])
    pc_m = tracker.ex_mem_pc
    unk_m = pc_m is UNKNOWN
    live_m = not unk_m and pc_m != EMPTY
    word_m = at(pc_m) if live_m else 0
    exmem = _stage("EX/MEM", (disasm(word_m) if word_m else "?") if live_m else None,
                       not unk_m and not live_m, [
        _field("alu result", "val", words[DUMP_EX_MEM_ALU]),
        _field("store data", "val", words[DUMP_EX_MEM_STORE]),
        _field("rs2", "reg", None if unk_m else (word_m >> 20) & 31, True),
        _field("rd", "reg", ce["rd"]),
        _field("pc+4", "pc", None if unk_m else pc4(pc_m, live_m), True),
        _field("funct3", "n", None if unk_m else (word_m >> 12) & 7, True),
        _field("mem_to_reg", "txt", MTR_NAMES.get(ce["mem_to_reg"], ce["mem_to_reg"]))],
        flags=_flags(ce, EX_MEM_FLAGS), pc=pc_m, unknown=unk_m)

    # ---- MEM/WB latch --------------------------------------------------
    cm = tracker.mem_wb_ctrl                     # dict or None
    pc_w = tracker.mem_wb_pc
    unk_w = pc_w is UNKNOWN
    live_w = not unk_w and pc_w != EMPTY
    word_w = at(pc_w) if live_w else 0
    memwb = _stage("MEM/WB", (disasm(word_w) if word_w else "?") if live_w else None,
                      not unk_w and not live_w, [
        _field("alu result", "val", words[DUMP_MEM_WB_ALU]),
        _field("mem data", "val", words[DUMP_MEM_WB_MEM]),
        _field("pc+4", "pc", None if unk_w else pc4(pc_w, live_w), True),
        _field("rd", "reg", None if cm is None else cm["rd"], True),
        _field("mem_to_reg", "txt",
               None if cm is None else MTR_NAMES.get(cm["mem_to_reg"], cm["mem_to_reg"]), True),
        _field("write-back", "val", words[DUMP_WB])],
        flags=_flags(cm, MEM_WB_FLAGS), pc=pc_w, unknown=unk_w)

    tracker.observe(pc_ex if live_ex else EMPTY, ce)
    return {"pc": pc_reg, "ifid": ifid, "idex": idex, "exmem": exmem, "memwb": memwb}

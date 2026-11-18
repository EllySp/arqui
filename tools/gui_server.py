#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Pipeline Studio - backend.
Serves gui/index.html and exposes a small JSON API that talks either to the
FPGA (debug_link.DebugLink over UART) or to the golden model (pipeline_sim).

Run:   pip install pyserial
       python gui_server.py            -> opens http://127.0.0.1:8765
Keep this file next to assembler.py, pipeline_sim.py, debug_link.py and index.html.
"""
import json, os, threading, webbrowser
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

import assembler, debug_link, pipeline_sim

HERE = os.path.dirname(os.path.abspath(__file__))
LOCK = threading.Lock()
S = dict(link=None, mode=None, words=[], listing=[])   # global session state

# ---------------------------------------------------------------- disassembler
ABI = debug_link.ABI_NAMES
R_OPS = {(0,0):"add",(0,32):"sub",(1,0):"sll",(2,0):"slt",(3,0):"sltu",(4,0):"xor",
         (5,0):"srl",(5,32):"sra",(6,0):"or",(7,0):"and"}
I_OPS = {0:"addi",2:"slti",3:"sltiu",4:"xori",6:"ori",7:"andi"}
L_OPS = {0:"lb",1:"lh",2:"lw",4:"lbu",5:"lhu"}

def disasm(w):
    if w == 0x13: return "nop"
    op, rd, f3 = w & 0x7F, (w >> 7) & 31, (w >> 12) & 7
    rs1, rs2, f7 = (w >> 15) & 31, (w >> 20) & 31, w >> 25
    imm_i = pipeline_sim.s32(pipeline_sim.imm_gen(w, 0b0010011))
    sg = lambda o: pipeline_sim.s32(pipeline_sim.imm_gen(w, o))
    r = lambda i: ABI[i]
    if op == 0b0110011: return f"{R_OPS.get((f3, f7), '?')} {r(rd)}, {r(rs1)}, {r(rs2)}"
    if op == 0b0010011:
        if f3 in (1, 5):
            return f"{'srai' if f7 == 32 else ['slli','','','','','srli'][f3]} {r(rd)}, {r(rs1)}, {rs2}"
        return f"{I_OPS.get(f3, '?')} {r(rd)}, {r(rs1)}, {imm_i}"
    if op == 0b0000011: return f"{L_OPS.get(f3, '?')} {r(rd)}, {imm_i}({r(rs1)})"
    if op == 0b0100011: return f"{['sb','sh','sw'][f3] if f3 < 3 else '?'} {r(rs2)}, {sg(op)}({r(rs1)})"
    if op == 0b1100011: return f"{'bne' if f3 & 1 else 'beq'} {r(rs1)}, {r(rs2)}, {sg(op):+d}"
    if op == 0b1101111: return f"jal {r(rd)}, {sg(op):+d}"
    if op == 0b1100111: return f"jalr {r(rd)}, {imm_i}({r(rs1)})"
    if op == 0b0110111: return f"lui {r(rd)}, 0x{w >> 12:x}"
    if op == 0b1110011: return "halt"
    return "nop*" if w == 0 else "?"

# ---------------------------------------------------------------- links
class SimLink:
    """Golden model with the same interface as debug_link.DebugLink."""
    def __init__(self): self.cpu = None; self.prog = []; self.halted = False
    def load_program(self, words): self.prog = list(words); self.reset()
    def reset(self): self.cpu = pipeline_sim.Processor(self.prog); self.halted = False
    def _dump(self):
        c = self.cpu; w = [x & 0xFFFFFFFF for x in c.regs]
        w += [int.from_bytes(c.dmem[i*4:i*4+4], "little") for i in range(32)]
        d, e, m, f = c.id_ex, c.ex_mem, c.mem_wb, c.if_id
        wb = m["alu"] if m["mem_to_reg"] == 0 else m["mem"] if m["mem_to_reg"] == 1 else m["pc4"]
        ctrl_d = (d["alu_op"] | d["alu_src"] << 3 | d["mem_read"] << 4 | d["mem_write"] << 5 |
                  d["reg_write"] << 6 | d["mem_to_reg"] << 7 | d["branch"] << 9 |
                  d["jump"] << 10 | d["is_jalr"] << 11 | d["halt"] << 12)
        ctrl_e = (e["mem_read"] | e["mem_write"] << 1 | e["reg_write"] << 2 |
                  e["mem_to_reg"] << 3 | e["halt"] << 5 | e["rd"] << 6)
        w += [c.pc, (f["valid"] << 31) | (f["pc"] & 0x7FFFFFFF), f["instr"],
              (d["valid"] << 31) | (d["pc"] & 0x7FFFFFFF),
              d["rs1d"], d["rs2d"], d["imm"], ctrl_d,
              e["alu"], e["rs2d"], ctrl_e, m["alu"], m["mem"], wb,
              (e["valid"] << 31) | (e["pc"] & 0x7FFFFFFF),
              (m["valid"] << 31) | (m["pc"] & 0x7FFFFFFF)]
        return w
    def step(self):
        if not self.halted: self.halted = bool(self.cpu.step())
        return self._dump()
    def run(self):
        while not self.halted and self.cpu.cycles < 20000: self.halted = bool(self.cpu.step())
        return self._dump()
    def dump(self): return self._dump()
    def close(self): pass

def state(words):
    link = S["link"]
    cpu = getattr(link, "cpu", None)
    if_id_w = words[debug_link.DUMP_IF_ID_PC] & 0xFFFFFFFF
    id_ex_w = words[debug_link.DUMP_ID_EX_PC] & 0xFFFFFFFF
    return dict(words=words, mode=S["mode"], cycles=cpu.cycles if cpu else None,
                halted=getattr(link, "halted", None),
                stages=dict(id=disasm(words[debug_link.DUMP_IF_ID_INSTR])
                               if if_id_w >> 31 else "bubble",
                            ex=disasm_pc(id_ex_w & 0x7FFFFFFF)
                               if id_ex_w >> 31 else "bubble",
                            pc=words[debug_link.DUMP_PC]))

def disasm_pc(pc):
    i = pc // 4
    return S["words"][i] if 0 <= i < len(S["words"]) else 0

def fix_stage_text(st):          # EX instruction text from its word (ID/EX has no instr word)
    sg = st["stages"]
    sg["ex"] = disasm(sg["ex"]) if isinstance(sg["ex"], int) else sg["ex"]
    return st

# ---------------------------------------------------------------- API
def api(path, body):
    if path == "/api/ports":
        try:
            from serial.tools import list_ports
            return [dict(dev=p.device, desc=p.description) for p in list_ports.comports()]
        except ImportError:
            return []
    if path == "/api/connect":
        if S["link"]: S["link"].close()
        if body["port"] == "sim":
            S["link"], S["mode"] = SimLink(), "sim"
        else:
            S["link"], S["mode"] = debug_link.DebugLink(body["port"]), "fpga"
        if S["words"]: S["link"].load_program(S["words"])
        return dict(mode=S["mode"])
    if path == "/api/assemble":
        words, labels, expanded = assembler.assemble(body["source"])
        S["words"] = words
        S["listing"] = [dict(addr=pc, hex=f"{w:08x}", text=f"{mn} {', '.join(ops)}", line=n)
                        for (n, mn, ops, pc), w in zip(expanded, words)]
        if S["link"]: S["link"].load_program(words)
        return dict(listing=S["listing"], labels=labels)
    link = S["link"]
    if link is None: raise RuntimeError("Not connected. Pick a port (or Simulator) first.")
    if path == "/api/reset":
        link.reset()
        if S["mode"] == "sim": return fix(state(link.dump()))
        return dict(ok=True)
    action = {"/api/run": link.run, "/api/step": link.step, "/api/dump": link.dump}[path]
    return fix(state(action()))

def fix(st):
    fix_stage_text(st); return st

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, data, ctype="application/json"):
        b = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            with open(os.path.join(HERE, "index.html"), "rb") as f:
                return self._send(200, f.read(), "text/html; charset=utf-8")
        if self.path == "/api/ports":
            return self._send(200, api("/api/ports", {}))
        self._send(404, {"error": "not found"})
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(n) or b"{}")
        try:
            with LOCK: self._send(200, api(self.path, body))
        except Exception as e:     # assembler errors, timeouts, serial errors...
            self._send(400, {"error": f"{type(e).__name__}: {e}"})

if __name__ == "__main__":
    srv = ThreadingHTTPServer(("127.0.0.1", 8765), H)
    print("Pipeline Studio -> http://127.0.0.1:8765  (Ctrl+C to stop)")
    threading.Timer(0.6, lambda: webbrowser.open("http://127.0.0.1:8765")).start()
    try: srv.serve_forever()
    except KeyboardInterrupt: pass

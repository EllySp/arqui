#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Pipeline Studio - backend.
Serves gui/index.html and exposes a small JSON API that talks either to the
FPGA (debug_link.DebugLink over UART) or to the golden model (pipeline_sim).

Run:   pip install pyserial
       python gui_server.py            -> opens http://127.0.0.1:8765
"""
import json, os, threading, webbrowser
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

from backend import assembler, debug_link, pipeline_view
from backend.sim_link import SimLink
from backend.macros.debug_map import DUMP_PC

HERE = os.path.dirname(os.path.abspath(__file__))
LOCK = threading.Lock()
STATE = dict(link=None, mode=None, words=[], listing=[],   # global session state
             tracker=pipeline_view.PipeTracker())

def halted_now(link):
    """SimLink knows if it halted; for the FPGA the tracker infers it."""
    h = getattr(link, "halted", None)
    return STATE["tracker"].halted if h is None else h

def state(words):
    """Raw dump -> JSON for the GUI: raw words + decoded pipeline latches."""
    link = STATE["link"]
    cpu = getattr(link, "cpu", None)
    pipe = pipeline_view.build(words, STATE["words"], STATE["tracker"])
    return dict(words=words, pc=words[DUMP_PC], mode=STATE["mode"], cycles=cpu.cycles if cpu else None,
                halted=halted_now(link), pipe=pipe)

# ---------------------------------------------------------------- API
def api_ports():
    try:
        from serial.tools import list_ports
        return [dict(dev=p.device, desc=p.description) for p in list_ports.comports()]
    except ImportError:
        return []

def api_connect(body):
    if STATE["link"]:
        STATE["link"].close()
    if body["port"] == "sim":
        STATE["link"], STATE["mode"] = SimLink(), "sim"
    else:
        STATE["link"], STATE["mode"] = debug_link.DebugLink(body["port"]), "fpga"
    STATE["tracker"].clear()
    if STATE["words"]:
        STATE["link"].load_program(STATE["words"])
    return dict(mode=STATE["mode"])

def api_assemble(body):
    words, labels, expanded = assembler.assemble(body["source"])
    STATE["words"] = words
    STATE["listing"] = [dict(addr=pc, hex=f"{word:08x}", text=f"{mn} {', '.join(ops)}", line=n)
                    for (n, mn, ops, pc), word in zip(expanded, words)]
    STATE["tracker"].clear()
    if STATE["link"]: STATE["link"].load_program(words)
    return dict(listing=STATE["listing"], labels=labels)

def api_actions(path, body):
    link, track = STATE["link"], STATE["tracker"]
    if link is None:
        raise RuntimeError("Not connected. Pick a port (or Simulator) first.")
    if path == "/api/reset":
        link.reset()
        track.clear()
        return state(link.dump()) if STATE["mode"] == "sim" else dict(ok=True)
    if path == "/api/step":
        was_halted = halted_now(link)       # a halted CPU does not shift its latches
        words = link.step()
        if not was_halted:
            track.advance()
        return state(words)
    if path == "/api/run":
        words = link.run()
        track.lose()                        # many cycles ran: EX/MEM, MEM/WB unknown
        track.halted = True                 # (the FPGA only answers once halted)
        return state(words)
    if path == "/api/dump":
        return state(link.dump())
    raise KeyError(path)

def api(path, body):
    if path == "/api/connect":
        return api_connect(body)
    if path == "/api/assemble":
        return api_assemble(body)
    return api_actions(path, body)

class HTTP_REQ(BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def _send(self, code, data, ctype="application/json"):
        data_bytes = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data_bytes))); self.end_headers(); self.wfile.write(data_bytes)
    
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            with open(os.path.join(HERE, "index.html"), "rb") as index:
                return self._send(200, index.read(), "text/html; charset=utf-8")
        if self.path == "/css/style.css":
            with open(os.path.join(HERE, "css/style.css"), "rb") as style:
                return self._send(200, style.read(), "text/css")
        if self.path == "/api/ports":
            return self._send(200, api_ports())
        self._send(404, {"error": "not found"})

    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(n) or b"{}")
        try:
            with LOCK: self._send(200, api(self.path, body))
        except Exception as e:     # assembler errors, timeouts, serial errors...
            self._send(400, {"error": f"{type(e).__name__}: {e}"})

if __name__ == "__main__":
    srv = ThreadingHTTPServer(("127.0.0.1", 8765), HTTP_REQ)
    print("Pipeline Studio -> http://127.0.0.1:8765  (Ctrl+C to stop)")
    threading.Timer(0.6, lambda: webbrowser.open("http://127.0.0.1:8765")).start()
    try: srv.serve_forever()
    except KeyboardInterrupt: pass
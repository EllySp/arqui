#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
============================================================================
 DEBUG LINK - PC <-> DEBUG UNIT (transporte UART)
============================================================================
 Capa de comunicacion con la FPGA por UART (pyserial). Solo transporte y
 definicion del protocolo; no sabe nada de la GUI.

 Protocolo con la debug unit (Verilog):
   PC->FPGA: 'L' + N(4 bytes LSB..) + programa (N*4 bytes)
             'C' continuo | 'S' step | 'D' dump | 'R' reset
   FPGA->PC: 80 palabras de 32 bits (LSB primero):
               0..31  registros | 32..63 memoria | 64..79 PC y latches

 La GUI (gui_server.py + index.html) usa DebugLink.
============================================================================
"""

import time

# --------------------------- configuracion ---------------------------------
BAUD = 19200
DUMP_WORDS = 80
DMEM_WORDS = 32          # palabras de memoria de datos que incluye el dump

CMD_LOAD = b'L'
CMD_CONT = b'C'
CMD_STEP = b'S'
CMD_DUMP = b'D'
CMD_RST  = b'R'

ABI_NAMES = [
    "zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
    "s0/fp", "s1", "a0", "a1", "a2", "a3", "a4", "a5",
    "a6", "a7", "s2", "s3", "s4", "s5", "s6", "s7",
    "s8", "s9", "s10", "s11", "t3", "t4", "t5", "t6",
]

LATCH_NAMES = [
    "PC actual",
    "IF/ID: PC (bit31=valid)",
    "IF/ID: instruccion",
    "ID/EX: PC (bit31=valid)",
    "ID/EX: dato rs1",
    "ID/EX: dato rs2",
    "ID/EX: inmediato",
    "ID/EX: control (packed)",
    "EX/MEM: resultado ALU",
    "EX/MEM: dato store",
    "EX/MEM: control (packed)",
    "MEM/WB: resultado ALU",
    "MEM/WB: dato memoria",
    "WB: dato final a escribir",
    "EX/MEM: PC (bit31=valid)",
    "MEM/WB: PC (bit31=valid)",
]

DUMP_PC = 64
DUMP_IF_ID_PC = 65
DUMP_IF_ID_INSTR = 66
DUMP_ID_EX_PC = 67
DUMP_ID_EX_CTRL = 71
DUMP_EX_MEM_CTRL = 74
DUMP_EX_MEM_PC = 78
DUMP_MEM_WB_PC = 79
LATCH_BASE = DUMP_PC


# ============================================================================
#  Capa de comunicacion
# ============================================================================
class DebugLink:
    def __init__(self, port, baud=BAUD, timeout=5):
        try:
            import serial
        except ImportError as e:
            raise RuntimeError(
                "Falta pyserial. Instalar con:  pip install pyserial") from e
        self.ser = serial.Serial(port, baud, timeout=timeout)
        time.sleep(0.2)               # algunos conversores USB se resetean
        self.ser.reset_input_buffer()
        self.ser.reset_output_buffer()
        self.last_dump = None

    def close(self):
        self.ser.close()

    # ---------------- comandos ----------------
    def reset(self):
        self.ser.write(CMD_RST)

    def load_program(self, words):
        """words: lista de enteros de 32 bits."""
        n = len(words)
        payload = bytearray()
        payload += CMD_LOAD
        payload += n.to_bytes(4, "little")
        for w in words:
            payload += (w & 0xFFFFFFFF).to_bytes(4, "little")
        self.ser.write(bytes(payload))
        self.ser.flush()
        time.sleep(0.05)              # la FSM resetea el procesador al final

    def run(self):
        self.ser.write(CMD_CONT)
        return self._recv_dump()

    def step(self):
        self.ser.write(CMD_STEP)
        return self._recv_dump()

    def dump(self):
        self.ser.write(CMD_DUMP)
        return self._recv_dump()

    # ---------------- recepcion del dump ----------------
    def _recv_dump(self):
        expected = DUMP_WORDS * 4
        data = b""
        deadline = time.time() + 30
        while len(data) < expected:
            chunk = self.ser.read(expected - len(data))
            if not chunk:
                if time.time() > deadline:
                    raise TimeoutError(
                        f"timeout esperando dump ({len(data)}/{expected} bytes)")
                continue
            data += chunk
        words = [int.from_bytes(data[i*4:(i+1)*4], "little")
                 for i in range(DUMP_WORDS)]
        self.last_dump = words
        return words

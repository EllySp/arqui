#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
============================================================================
 INTERFAZ PC <-> DEBUG UNIT (CLI)
============================================================================
 Habla con la FPGA por UART (pyserial). Comandos del menu:

   load <archivo.asm>   ensambla y carga el programa en la memoria de instr.
   run                  modo continuo: corre hasta el HALT y muestra todo
   step [n]             modo paso a paso: n ciclos (default 1), muestra todo
   dump                 pide el estado actual sin ejecutar
   reset                resetea el procesador (PC=0, pipeline vacio)
   regs                 muestra solo registros (del ultimo dump recibido)
   mem [k]              muestra solo memoria (k palabras, del ultimo dump)
   quit                 salir

 Protocolo con la debug unit (Verilog):
   PC->FPGA: 'L' + N(4 bytes LSB..) + programa (N*4 bytes)
             'C' continuo | 'S' step | 'D' dump | 'R' reset
   FPGA->PC: 78 palabras de 32 bits (LSB primero):
             0..31  registros | 32..63 memoria | 64..77 PC y latches
============================================================================
"""

import sys
import time

try:
    import serial
    from serial.tools import list_ports
except ImportError:
    print("Falta pyserial. Instalar con:  pip install pyserial")
    sys.exit(1)

import assembler

# --------------------------- configuracion ---------------------------------
BAUD = 19200
DUMP_WORDS = 78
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
    "IF/ID: PC",
    "IF/ID: instruccion",
    "ID/EX: PC",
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
]


# ============================================================================
#  Capa de comunicacion
# ============================================================================
class DebugLink:
    def __init__(self, port, baud=BAUD, timeout=5):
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


# ============================================================================
#  Presentacion
# ============================================================================
def s32(v):
    """interpreta como signed 32 bits"""
    return v - 0x100000000 if v & 0x80000000 else v


def print_regs(words):
    print("=" * 74)
    print("BANCO DE REGISTROS".center(74))
    print("=" * 74)
    for row in range(8):
        cols = []
        for c in range(4):
            i = row + c * 8
            v = words[i]
            cols.append(f"x{i:<2}({ABI_NAMES[i]:>5}) = 0x{v:08X} ({s32(v):>11})")
        print("  ".join(cols))
    print("=" * 74)


def print_mem(words, k=DMEM_WORDS):
    print("-" * 74)
    print("MEMORIA DE DATOS (palabra = 4 bytes, little-endian)".center(74))
    print("-" * 74)
    for row in range(0, k, 4):
        cols = []
        for j in range(4):
            i = row + j
            if i >= k:
                break
            v = words[32 + i]
            cols.append(f"[{i*4:>3}] = 0x{v:08X} ({s32(v):>11})")
        print("  ".join(cols))
    print("-" * 74)


def print_latches(words):
    print("-" * 74)
    print("PC Y LATCHES DEL PIPELINE".center(74))
    print("-" * 74)
    for i, name in enumerate(LATCH_NAMES):
        v = words[64 + i]
        print(f"  {name:<28} = 0x{v:08X}")
    print("-" * 74)


def print_all(words, mem_words=DMEM_WORDS):
    print_regs(words)
    print_mem(words, mem_words)
    print_latches(words)


# ============================================================================
#  CLI
# ============================================================================
HELP = """
comandos:
  load <archivo.asm>   ensambla y carga el programa por UART
  run                  ejecuta hasta HALT (modo continuo) y muestra el estado
  step [n]             ejecuta n ciclos (default 1) mostrando el estado
  dump                 muestra el estado actual sin ejecutar
  reset                resetea PC y pipeline
  regs                 muestra registros del ultimo dump
  mem [k]              muestra k palabras de memoria del ultimo dump
  ports                lista puertos serie disponibles
  help                 esta ayuda
  quit                 salir
"""


def pick_port():
    ports = list(list_ports.comports())
    if not ports:
        print("No se encontraron puertos serie.")
        return None
    print("Puertos disponibles:")
    for i, p in enumerate(ports):
        print(f"  [{i}] {p.device} - {p.description}")
    sel = input("Elegi el numero de puerto (o Enter para 0): ").strip()
    idx = int(sel) if sel else 0
    return ports[idx].device


def main():
    print("=" * 74)
    print(" INTERFAZ DEBUG UNIT - Procesador RISC-V segmentado ".center(74))
    print("=" * 74)

    port = None
    # puerto por linea de comandos:  python interface.py COM5
    for a in sys.argv[1:]:
        if a.upper().startswith("COM") or a.startswith("/dev/"):
            port = a
    if port is None:
        port = pick_port()
    if port is None:
        return

    try:
        link = DebugLink(port)
    except serial.SerialException as e:
        print(f"No pude abrir {port}: {e}")
        return

    print(f"Conectado a {port} @ {BAUD} baudios.")
    print(HELP)

    while True:
        try:
            line = input("debug> ").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            break
        if not line:
            continue
        parts = line.split()
        cmd, args = parts[0].lower(), parts[1:]

        try:
            if cmd == "quit" or cmd == "exit":
                break

            elif cmd == "help":
                print(HELP)

            elif cmd == "ports":
                for p in list_ports.comports():
                    print(f"  {p.device} - {p.description}")

            elif cmd == "load":
                if not args:
                    print("uso: load <archivo.asm>")
                    continue
                with open(args[0], "r", encoding="utf-8") as f:
                    src = f.read()
                words, labels, _ = assembler.assemble(src)
                print(f"ensamblado OK: {len(words)} instrucciones")
                link.load_program(words)
                print("programa cargado en la FPGA (procesador reseteado)")

            elif cmd == "run":
                print("ejecutando en modo continuo...")
                t0 = time.time()
                words = link.run()
                dt = time.time() - t0
                print(f"programa terminado (halt alcanzado). "
                      f"dump recibido en {dt:.2f}s")
                print_all(words)

            elif cmd == "step":
                n = int(args[0]) if args else 1
                for i in range(n):
                    words = link.step()
                    print(f"--- paso {i+1}/{n} ---")
                    print_all(words)

            elif cmd == "dump":
                words = link.dump()
                print_all(words)

            elif cmd == "reset":
                link.reset()
                print("procesador reseteado (PC=0, pipeline vacio)")

            elif cmd == "regs":
                if link.last_dump is None:
                    print("todavia no hay dump: usa run/step/dump primero")
                else:
                    print_regs(link.last_dump)

            elif cmd == "mem":
                k = int(args[0]) if args else DMEM_WORDS
                if link.last_dump is None:
                    print("todavia no hay dump: usa run/step/dump primero")
                else:
                    print_mem(link.last_dump, k)

            else:
                print(f"comando desconocido: {cmd} (help para ayuda)")

        except TimeoutError as e:
            print(f"TIMEOUT: {e}")
            print("  (la FPGA respondio? esta cargado el bitstream? "
                  "el baudrate coincide? hay HALT en el programa?)")
        except assembler.AssemblerError as e:
            print(f"ERROR de assembler: {e}")
        except FileNotFoundError:
            print(f"no existe el archivo: {args[0] if args else ''}")
        except ValueError as e:
            print(f"argumento invalido: {e}")

    link.close()
    print("chau!")


if __name__ == "__main__":
    main()

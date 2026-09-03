#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
============================================================================
 ASSEMBLER RISC-V (subconjunto RV32I del TP Final)
============================================================================
 Traduce un programa .asm a lenguaje de maquina.

 Uso:
     python assembler.py programa.asm
     python assembler.py programa.asm -o programa.hex
     python assembler.py programa.asm --print        # muestra el hex por pantalla

 Salida: archivo .hex con UNA palabra de 32 bits por linea (8 digitos hex),
 listo para $readmemh en simulacion y para la interfaz (que lo manda por UART
 a la FPGA, byte por byte, LSB primero).

 Soporta:
   - R:    add sub sll srl sra and or xor slt sltu
   - I:    addi slti sltiu xori ori andi slli srli srai
   - LOAD: lb lh lw lbu lhu            (formato: lw x1, 8(x2))
   - S:    sb sh sw                    (formato: sw x1, 8(x2))
   - B:    beq bne                     (con etiquetas)
   - J:    jal                         (con etiquetas)
   - jalr: jalr x1, 0(x2)   (tambien "jalr x2" -> jalr x1, 0(x2))
   - U:    lui
   - HALT: halt                        (instruccion custom de fin de programa)
   - Pseudos: nop, j, ret, mv, li (li se expande a lui+addi si hace falta)
   - Etiquetas:  "loop:"  (referenciables desde beq/bne/jal)
   - Comentarios: # y ;
============================================================================
"""

import sys
import re

# ----------------------------------------------------------------------------
# Tabla de registros: x0..x31 + nombres ABI
# ----------------------------------------------------------------------------
REGS = {f"x{i}": i for i in range(32)}
REGS.update({
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4,
    "t0": 5, "t1": 6, "t2": 7,
    "s0": 8, "fp": 8, "s1": 9,
    "a0": 10, "a1": 11, "a2": 12, "a3": 13, "a4": 14,
    "a5": 15, "a6": 16, "a7": 17,
    "s2": 18, "s3": 19, "s4": 20, "s5": 21, "s6": 22, "s7": 23,
    "s8": 24, "s9": 25, "s10": 26, "s11": 27,
    "t3": 28, "t4": 29, "t5": 30, "t6": 31,
})

# ----------------------------------------------------------------------------
# Opcodes
# ----------------------------------------------------------------------------
OP_R     = 0b0110011
OP_I     = 0b0010011
OP_LOAD  = 0b0000011
OP_S     = 0b0100011
OP_B     = 0b1100011
OP_JAL   = 0b1101111
OP_JALR  = 0b1100111
OP_LUI   = 0b0110111
OP_HALT  = 0b1110011

# ----------------------------------------------------------------------------
# Tabla de instrucciones: nombre -> (formato, funct3, funct7)
# formatos: R, I (ALU inmediata), SH (shifts inmediatos), L (load),
#           S (store), B (branch), J (jal), JR (jalr), U (lui), H (halt)
# ----------------------------------------------------------------------------
INSTR = {
    # R-type
    "add":  ("R", 0b000, 0b0000000),
    "sub":  ("R", 0b000, 0b0100000),
    "sll":  ("R", 0b001, 0b0000000),
    "slt":  ("R", 0b010, 0b0000000),
    "sltu": ("R", 0b011, 0b0000000),
    "xor":  ("R", 0b100, 0b0000000),
    "srl":  ("R", 0b101, 0b0000000),
    "sra":  ("R", 0b101, 0b0100000),
    "or":   ("R", 0b110, 0b0000000),
    "and":  ("R", 0b111, 0b0000000),
    # I-type (ALU)
    "addi": ("I", 0b000, None),
    "slti": ("I", 0b010, None),
    "sltiu": ("I", 0b011, None),
    "xori": ("I", 0b100, None),
    "ori":  ("I", 0b110, None),
    "andi": ("I", 0b111, None),
    # shifts con inmediato (shamt)
    "slli": ("SH", 0b001, 0b0000000),
    "srli": ("SH", 0b101, 0b0000000),
    "srai": ("SH", 0b101, 0b0100000),
    # loads
    "lb":  ("L", 0b000, None),
    "lh":  ("L", 0b001, None),
    "lw":  ("L", 0b010, None),
    "lbu": ("L", 0b100, None),
    "lhu": ("L", 0b101, None),
    # stores
    "sb": ("S", 0b000, None),
    "sh": ("S", 0b001, None),
    "sw": ("S", 0b010, None),
    # branches
    "beq": ("B", 0b000, None),
    "bne": ("B", 0b001, None),
    # saltos
    "jal":  ("J", None, None),
    "jalr": ("JR", 0b000, None),
    # upper immediate
    "lui": ("U", None, None),
    # fin de programa (custom)
    "halt": ("H", None, None),
}


class AssemblerError(Exception):
    pass


def parse_int(tok):
    """Parsea un entero decimal, hex (0x), binario (0b) o negativo."""
    tok = tok.strip()
    try:
        return int(tok, 0)
    except ValueError:
        # int(...,0) no banca "-10" con base 0 en algunas versiones viejas
        if tok.startswith("-"):
            return -int(tok[1:], 0)
        raise


def check_range(val, bits_signed, ctx):
    lo = -(1 << (bits_signed - 1))
    hi = (1 << (bits_signed - 1)) - 1
    if not (lo <= val <= hi):
        raise AssemblerError(f"{ctx}: valor {val} fuera de rango [{lo},{hi}]")


# ----------------------------------------------------------------------------
# Encoders por formato (cada uno devuelve la palabra de 32 bits)
# ----------------------------------------------------------------------------
def enc_r(funct7, rs2, rs1, funct3, rd, opcode=OP_R):
    return ((funct7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) \
         | ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | opcode


def enc_i(imm, rs1, funct3, rd, opcode=OP_I):
    return ((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) \
         | ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | opcode


def enc_s(imm, rs2, rs1, funct3):
    return (((imm >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) \
         | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) \
         | ((imm & 0x1F) << 7) | OP_S


def enc_b(imm, rs2, rs1, funct3):
    # imm es el offset en bytes (multiplo de 2), rango signed 13 bits
    check_range(imm, 13, "branch")
    if imm % 2 != 0:
        raise AssemblerError("branch: offset impar (debe ser multiplo de 2)")
    imm12 = (imm >> 12) & 0x1
    imm11 = (imm >> 11) & 0x1
    imm10_5 = (imm >> 5) & 0x3F
    imm4_1 = (imm >> 1) & 0xF
    return (imm12 << 31) | (imm10_5 << 25) | ((rs2 & 0x1F) << 20) \
         | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) \
         | (imm4_1 << 8) | (imm11 << 7) | OP_B


def enc_u(imm20, rd, opcode=OP_LUI):
    return ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | opcode


def enc_j(imm, rd):
    # imm es el offset en bytes (multiplo de 2), rango signed 21 bits
    check_range(imm, 21, "jal")
    if imm % 2 != 0:
        raise AssemblerError("jal: offset impar (debe ser multiplo de 2)")
    imm20 = (imm >> 20) & 0x1
    imm19_12 = (imm >> 12) & 0xFF
    imm11 = (imm >> 11) & 0x1
    imm10_1 = (imm >> 1) & 0x3FF
    return (imm20 << 31) | (imm10_1 << 21) | (imm11 << 20) \
         | (imm19_12 << 12) | ((rd & 0x1F) << 7) | OP_JAL


# ----------------------------------------------------------------------------
# Parser de operandos con formato "inmediato(registro)":  lw x1, 8(x2)
# ----------------------------------------------------------------------------
MEM_RE = re.compile(r"^\s*(-?\w+)\s*\(\s*(\w+)\s*\)\s*$")


def parse_mem_operand(tok, ctx):
    """'8(x2)' -> (8, 2). Tambien acepta '(x2)' como 0(x2)."""
    m = MEM_RE.match(tok)
    if not m:
        raise AssemblerError(f"{ctx}: formato invalido '{tok}', esperado imm(reg)")
    imm_s, reg_s = m.group(1), m.group(2)
    if reg_s not in REGS:
        raise AssemblerError(f"{ctx}: registro desconocido '{reg_s}'")
    return parse_int(imm_s) if imm_s else 0, REGS[reg_s]


# ----------------------------------------------------------------------------
# Ensamblado de una linea (devuelve lista de palabras: li puede dar 2)
# ----------------------------------------------------------------------------
def assemble_line(mnemonic, operands, pc, labels):
    """Devuelve una lista de palabras de 32 bits (casi siempre 1 sola)."""
    if mnemonic not in INSTR:
        raise AssemblerError(f"instruccion desconocida: '{mnemonic}'")

    fmt, funct3, funct7 = INSTR[mnemonic]

    if fmt == "R":
        rd, rs1, rs2 = [REGS[o] for o in operands]
        return [enc_r(funct7, rs2, rs1, funct3, rd)]

    if fmt == "I":
        rd, rs1 = REGS[operands[0]], REGS[operands[1]]
        imm = parse_int(operands[2])
        check_range(imm, 12, mnemonic)
        return [enc_i(imm, rs1, funct3, rd)]

    if fmt == "SH":
        rd, rs1 = REGS[operands[0]], REGS[operands[1]]
        shamt = parse_int(operands[2])
        if not (0 <= shamt <= 31):
            raise AssemblerError(f"{mnemonic}: shamt {shamt} fuera de rango [0,31]")
        imm = (funct7 << 5) | shamt       # en shifts, imm[11:5] es funct7
        return [enc_i(imm, rs1, funct3, rd)]

    if fmt == "L":
        rd = REGS[operands[0]]
        imm, rs1 = parse_mem_operand(operands[1], mnemonic)
        check_range(imm, 12, mnemonic)
        return [enc_i(imm, rs1, funct3, rd, opcode=OP_LOAD)]

    if fmt == "S":
        rs2 = REGS[operands[0]]
        imm, rs1 = parse_mem_operand(operands[1], mnemonic)
        check_range(imm, 12, mnemonic)
        return [enc_s(imm, rs2, rs1, funct3)]

    if fmt == "B":
        rs1, rs2 = REGS[operands[0]], REGS[operands[1]]
        target = resolve_label(operands[2], labels, mnemonic)
        offset = target - pc
        return [enc_b(offset, rs2, rs1, funct3)]

    if fmt == "J":
        if len(operands) == 1:            # "jal etiqueta" -> rd = ra (x1)
            rd, target_s = 1, operands[0]
        else:
            rd, target_s = REGS[operands[0]], operands[1]
        target = resolve_label(target_s, labels, mnemonic)
        offset = target - pc
        return [enc_j(offset, rd)]

    if fmt == "JR":
        if len(operands) == 1:            # "jalr x2" -> jalr ra, 0(x2)
            rd, imm, rs1 = 1, 0, REGS[operands[0]]
        elif MEM_RE.match(operands[1]):   # jalr rd, imm(rs1)
            rd = REGS[operands[0]]
            imm, rs1 = parse_mem_operand(operands[1], mnemonic)
        else:                             # jalr rd, rs1, imm
            rd, rs1 = REGS[operands[0]], REGS[operands[1]]
            imm = parse_int(operands[2])
        check_range(imm, 12, mnemonic)
        return [enc_i(imm, rs1, funct3, rd, opcode=OP_JALR)]

    if fmt == "U":
        rd = REGS[operands[0]]
        imm = parse_int(operands[1])
        if not (0 <= imm <= 0xFFFFF):
            raise AssemblerError(f"lui: inmediato {imm} fuera de rango [0, 0xFFFFF]")
        return [enc_u(imm, rd)]

    if fmt == "H":
        return [OP_HALT]                  # 0x00000073

    raise AssemblerError(f"formato no implementado: {fmt}")


def resolve_label(tok, labels, ctx):
    """Si es etiqueta devuelve su direccion; si es numero, el numero."""
    if tok in labels:
        return labels[tok]
    return parse_int(tok)


# ----------------------------------------------------------------------------
# Pseudo-instrucciones (se expanden ANTES de assemble_line)
# ----------------------------------------------------------------------------
def expand_pseudo(mnemonic, operands):
    """Devuelve una lista de (mnemonic, operands) ya expandida."""
    if mnemonic == "nop":
        return [("addi", ["x0", "x0", "0"])]
    if mnemonic == "mv":
        return [("addi", [operands[0], operands[1], "0"])]
    if mnemonic == "j":
        return [("jal", ["x0", operands[0]])]
    if mnemonic == "ret":
        return [("jalr", ["x0", "0(ra)"])]
    if mnemonic == "li":
        rd = operands[0]
        val = parse_int(operands[1]) & 0xFFFFFFFF
        # si entra en 12 bits con signo, un solo addi
        if val <= 0x7FF or val >= 0xFFFFF800:
            signed = val if val <= 0x7FF else val - 0x100000000
            return [("addi", [rd, "x0", str(signed)])]
        # caso general: lui + addi (con ajuste por el signo del addi)
        upper = (val + 0x800) >> 12
        lower = val - (upper << 12)
        if lower >= 0x800:
            lower -= 0x1000
        return [("lui", [rd, str(upper & 0xFFFFF)]),
                ("addi", [rd, rd, str(lower)])]
    return [(mnemonic, operands)]


# ----------------------------------------------------------------------------
# Ensamblador completo (dos pasadas: etiquetas, luego codigo)
# ----------------------------------------------------------------------------
def tokenize(line):
    """'add x1, x2, x3' -> ('add', ['x1','x2','x3']). Respeta 8(x2)."""
    line = line.strip()
    if not line:
        return None, []
    parts = line.split(None, 1)           # separa mnemonico del resto
    mnemonic = parts[0].lower()
    operands = []
    if len(parts) > 1:
        # separa por comas, pero "8(x2)" queda como un solo token
        operands = [o.strip() for o in parts[1].split(",") if o.strip()]
    return mnemonic, operands


def assemble(source):
    """Recibe el texto del programa y devuelve lista de palabras de 32 bits."""
    raw_lines = []
    for n, line in enumerate(source.splitlines(), start=1):
        # sacar comentarios
        line = line.split("#")[0].split(";")[0].strip()
        if line and not line.startswith("."):
            raw_lines.append((n, line))

    # ---- pasada 1: etiquetas y expansion de pseudos ----
    labels = {}
    expanded = []                          # (n_linea, mnemonic, operands, pc)
    pc = 0
    for n, line in raw_lines:
        while True:
            m = re.match(r"^([A-Za-z_]\w*)\s*:\s*(.*)$", line)
            if not m:
                break
            label, line = m.group(1), m.group(2).strip()
            if label in labels:
                raise AssemblerError(f"linea {n}: etiqueta repetida '{label}'")
            labels[label] = pc
            if not line:
                break
        if not line:
            continue
        mnemonic, operands = tokenize(line)
        for mn, ops in expand_pseudo(mnemonic, operands):
            expanded.append((n, mn, ops, pc))
            pc += 4

    # ---- pasada 2: ensamblar ----
    words = []
    for n, mnemonic, operands, pc in expanded:
        try:
            ws = assemble_line(mnemonic, operands, pc, labels)
            words.extend(ws)
        except AssemblerError as e:
            raise AssemblerError(f"linea {n}: {e}")
    return words, labels, expanded


def to_hex_lines(words):
    return [f"{w:08x}" for w in words]


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        sys.exit(1)

    src_file = args[0]
    out_file = None
    do_print = "--print" in args
    if "-o" in args:
        i = args.index("-o")
        out_file = args[i + 1]

    with open(src_file, "r", encoding="utf-8") as f:
        source = f.read()

    try:
        words, labels, expanded = assemble(source)
    except AssemblerError as e:
        print(f"ERROR: {e}")
        sys.exit(1)

    if out_file is None:
        out_file = re.sub(r"\.\w+$", "", src_file) + ".hex"

    with open(out_file, "w", encoding="ascii") as f:
        f.write("\n".join(to_hex_lines(words)) + "\n")

    print(f"OK: {len(words)} instrucciones -> {out_file}")
    if labels:
        print("Etiquetas:")
        for name, addr in labels.items():
            print(f"  {name:<16} = 0x{addr:08x} (instr {addr//4})")
    if do_print:
        print("\n  addr   hex        fuente")
        for (n, mn, ops, pc), w in zip(expanded, words):
            print(f"  {pc:04x}   {w:08x}   {mn} {' '.join(ops)}  (linea {n})")


if __name__ == "__main__":
    main()

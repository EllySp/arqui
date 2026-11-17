# ============================================================================
# TEST: aritmetica basica, forwarding y stall
# Verificamos las siguientes instrucciones: add, sub, and, or, xor, sll, srl, sra, slt, sltu, addi
# ============================================================================

    addi x1, x0, 10      # x1 = 10
    addi x2, x0, 20      # x2 = 20
    add  x3, x1, x2      # x3 = 30          (forwarding EX/MEM->EX en ambos)
    sub  x4, x1, x2      # x4 = -10
    and  x5, x1, x2      # x5 = 10 & 20 = 0
    or   x6, x1, x2      # x6 = 10 | 20 = 30
    xor  x7, x1, x2      # x7 = 10 ^ 20 = 30 (01010 ^ 10100 = 11110)
    sll  x8, x3, x1      # x8 = 30 << 10 = 30720 (shamt = x1 & 31 = 10)
    srl  x9, x3, x2      # x9 = 30 >> 20 = 0 (shamt = x2 & 31 = 20)
    addi x10, x0, -8     # x10 = -8
    sra  x11, x10, x1    # x11 = -8 >>> 10 = -1 (aritmetico, replica signo)
    slt  x12, x4, x1     # x12 = (-10 < 10) = 1
    sltu x13, x4, x1     # x13 = (0xFFFFFFF6 < 10) = 0
    addi x14, x0, 100    # x14 = 100
    addi x15, x0, 50     # x15 = 50
    halt                 # fin del programa

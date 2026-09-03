# ============================================================================
# TEST 2: memoria - sw, sh, sb, lw, lh, lb, lbu, lhu
# Idea: escribir patrones y releerlos con distintos anchos.
# Direcciones de memoria de datos usadas: 0..15
# Resultado esperado (memoria, verificado con pipeline_sim.py, 21 ciclos):
#   [0]  = 0x12345678
#   [4]  = 0x0000BCDE  (sh escribe los 2 bytes BAJOS de x2)
#   [8]  = 0x0000005A  (sb escribe 1 byte)
#   [12] = 0x12345678  (load seguido de store, forwarding MEM->MEM)
# ============================================================================

    lui  x1, 0x12345         # x1 = 0x12345000
    addi x1, x1, 0x678       # x1 = 0x12345678
    sw   x1, 0(x0)           # mem[0..3] = 0x12345678

    lui  x2, 0xABCDE         # x2 = 0xABCDE000 -> ojo: lui carga 20 bits
    srli x2, x2, 12          # x2 = 0x000ABCDE
    sh   x2, 4(x0)           # mem[4..5] = 0xBCDE (little-endian)

    addi x3, x0, 0x5A        # x3 = 0x5A
    sb   x3, 8(x0)           # mem[8] = 0x5A

    # relectura con distintos anchos
    lw   x5, 0(x0)           # x5 = 0x12345678
    lh   x6, 0(x0)           # x6 = 0x5678
    lhu  x7, 0(x0)           # x7 = 0x5678
    lb   x8, 1(x0)           # x8 = 0x56 (byte 1 de 0x12345678, little-endian)
    lbu  x9, 1(x0)           # x9 = 0x56 (mismo byte, sin signo)
    lh   x10, 4(x0)          # x10 = 0xFFFFBCDE (signo!)
    lhu  x11, 4(x0)          # x11 = 0x0000BCDE

    # load seguido de store (riesgo MEM->MEM, forwarding de store)
    lw   x12, 0(x0)          # x12 = 0x12345678
    sw   x12, 12(x0)         # mem[12..15] = 0x12345678

    halt

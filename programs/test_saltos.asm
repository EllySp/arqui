# ============================================================================
# TEST 3: saltos y branches - beq, bne, jal, jalr, lui
# Cuenta del 1 al 5 con un loop, llama una subrutina y vuelve.
# Resultado esperado (verificado con pipeline_sim.py, 44 ciclos):
#   x1 = 0x24 (jal le escribe la direccion de retorno; NADIE la restaura,
#             queda con ese valor - es lo que hace "ra" en RISC-V real)
#   x5 = 5 (contador final)
#   x6 = 15 (suma 5+4+3+2+1; el addi x6,-1 del camino no tomado NO corre)
#   x10 = 42 (puesto por la subrutina)
#   x11 = 111 (puesto al volver de la subrutina)
# ============================================================================

    addi x5, x0, 0           # contador = 0
    addi x6, x0, 0           # acumulador = 0
    addi x7, x0, 5           # limite = 5

loop:
    addi x5, x5, 1           # contador++
    add  x6, x6, x5          # acumulador += contador
    bne  x5, x7, loop        # si contador != 5, seguir  (branch hacia atras)

    beq  x5, x7, fin_loop    # tiene que saltar (son iguales)
    addi x6, x0, -1          # NO deberia ejecutarse (queda en el camino)
fin_loop:

    jal  x1, subrutina       # llamar: x1 = direccion de retorno
    addi x11, x0, 111        # al volver: x11 = 111
    j    fin                 # salto incondicional al final (pseudo de jal x0)

subrutina:
    addi x10, x0, 42         # x10 = 42
    jalr x0, 0(x1)           # ret: salta a la direccion guardada en x1

fin:
    halt

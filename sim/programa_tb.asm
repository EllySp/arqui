# Programa de prueba para tb_processor.v
# Cubre: ALU, forwarding (EX/MEM y MEM/WB), load-use stall, store,
#        branch NO tomado, y halt.
# Resultados esperados:
#   x1=5  x2=10  x3=15  x4=15  x5=20  x6=1  x7=7   mem[0]=15

    addi x1, x0, 5      # x1 = 5
    addi x2, x0, 10     # x2 = 10
    add  x3, x1, x2     # x3 = 15          (forwarding EX/MEM en ambos operandos)
    sw   x3, 0(x0)      # mem[0] = 15      (store con dato forwardeado)
    lw   x4, 0(x0)      # x4 = 15
    add  x5, x4, x1     # x5 = 20          (LOAD-USE: stall de 1 ciclo + fwd)
    beq  x3, x5, salto  # 15 == 20? NO -> branch no tomado
    addi x6, x0, 1      # x6 = 1           (se ejecuta porque no salto)
salto:
    addi x7, x0, 7      # x7 = 7
    jal  x9, salto_2
    addi x10, x7, 6
salto_2:
    xori x8, x7, 6
    halt

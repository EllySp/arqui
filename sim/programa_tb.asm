# Programa de prueba para tb_processor.v
# Cubre: ALU, forwarding (EX/MEM y MEM/WB), load-use stall, store,
#        branch NO tomado, link de jal/jalr usado inmediatamente, y halt.
# Resultados esperados:
#   x1=5  x2=10  x3=15  x4=15  x5=20  x6=1  x7=7   mem[0]=15
#   x9=0x28  x11=0x34  x13=0x34  x16=0x44  x18=0x44
#   x10=x12=x17=0 (instrucciones saltadas)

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
    # --- Regresion: link de JAL usado inmediatamente en el target ---
    jal  x11, jal_link_target
    addi x12, x0, 111   # no debe ejecutarse
jal_link_target:
    add  x13, x11, x0   # x13 = link de jal = 0x34 (52)
    # --- Regresion: link de JALR ---
    addi x15, x0, 72    # 0x48 = direccion de jalr_link_target
    jalr x16, 0(x15)
    addi x17, x0, 111   # no debe ejecutarse
jalr_link_target:
    add  x18, x16, x0   # x18 = link de jalr = 0x44 (68)
    halt

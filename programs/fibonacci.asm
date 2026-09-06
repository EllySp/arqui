# ============================================================================
# FIBONACCI: calcula los primeros 10 numeros y los guarda en memoria
# mem[0], mem[4], ..., mem[36] = 0, 1, 1, 2, 3, 5, 8, 13, 21, 34
# Usa: loop con branch, stores con forwarding, contador de direcciones
# ============================================================================

    addi x5, x0, 0           # x5 = fib(i-2) = 0
    addi x6, x0, 1           # x6 = fib(i-1) = 1
    addi x7, x0, 10          # x7 = cantidad de terminos
    addi x8, x0, 0           # x8 = indice i = 0
    addi x9, x0, 0           # x9 = puntero de memoria (byte address)

loop:
    sw   x5, 0(x9)           # guardar fib actual
    add  x10, x5, x6         # x10 = fib(i) = fib(i-2) + fib(i-1)
    addi x5, x6, 0           # correr la ventana: fib(i-2) = fib(i-1)
    addi x6, x10, 0          #               fib(i-1) = fib(i)
    addi x9, x9, 4           # avanzar puntero (1 palabra)
    addi x8, x8, 1           # i++
    bne  x8, x7, loop        # repetir 10 veces

    # al terminar, releer el ultimo valor para verificar en registros
    lw   x11, 36(x0)         # x11 = 34
    halt

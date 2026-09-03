# TRABAJO FINAL - PIPELINE PROCESADOR RISC-V SEGMENTADO

> **TP Final - Arquitectura de Computadoras - 2025**
>
> Este documento NO es un informe formal. Es una guía paso a paso, módulo a módulo, con
> explicación de todo lo que hay que hacer, por qué se hizo así, cómo está conectado y
> cómo verificarlo. Todo vinculado con la teoría que vimos en clase y el material de la
> materia (Patterson & Hennessy, los PDFs del teórico, los TPs anteriores).

---

## 0. ANTES DE EMPEZAR: ¿QUÉ PIDE LA CONSIGNA?

El TP Final pide **tres cosas conectadas**:

1. **Un procesador RISC-V con pipeline de 5 etapas** (IF, ID, EX, MEM, WB) que ejecute
   un subconjunto de RV32I.
2. **Una Debug Unit** que se comunique por UART con la PC para: cargar programas,
   ejecutar (continuo o paso a paso), y volcar el estado del procesador (registros,
   memorias, latches).
3. **Una interfaz** (CLI, GUI o TUI) en la PC para mandar comandos y mostrar los datos.

La consigna está en `TRABAJO FINAL 2025.pptx.pdf` y pide explícitamente:

> *Documentar decisiones y su porqué.*
> *El clock no debe verse intervenido.*
> *Los programas se cargan y recargan por UART sin resintetizar.*
> *Creatividad al mostrar datos.*
> *Responder las preguntas de la consigna.*

---

## 1. ÍNDICE GENERAL

| Sección | Contenido |
|---------|-----------|
| 0 | Consigna resumida |
| 1 | Índice |
| 2 | Material de referencia (teoría vinculada) |
| 2B | **TEORÍA de verdad: pipeline, CPI real, riesgos, UART, FSM** |
| 3 | Arquitectura general (big picture) |
| 3-BIS | ¿Por qué hay un .asm y un .hex? (son el mismo programa) |
| 4 | Decisiones de diseño (todas, con justificación) |
| 5 | La ALU (32 bits, RV32I) |
| 6 | ALU Control |
| 7 | Control Unit (señales de control por opcode) |
| 8 | Immediate Generator |
| 9 | Banco de registros (con bypass WB → ID) |
| 10 | Memoria de instrucciones |
| 11 | Memoria de datos (byte-addressable, little-endian) |
| 12 | Latches del pipeline (IF/ID, ID/EX, EX/MEM, MEM/WB) |
| 13 | Hazard Detection Unit (load-use stall) |
| 14 | Forwarding Unit (cortocircuito) |
| 15 | **PROCESSOR.V: el pipeline completo cableado** |
| 16 | Timing del pipeline (ciclo a ciclo VERIFICADO) |
| 16-BIS | Biografía de una instrucción (lw, señal por señal) |
| 17 | Riesgos resueltos (data forwarding, load stall, control flush) |
| 18 | HALT: cómo se vacía el pipeline al terminar (comportamiento REAL) |
| 19 | Debug Unit (UART + FSM de control) |
| 20 | Protocolo UART completo (comandos, dump y walkthrough byte a byte) |
| 21 | Baud Rate Generator + UART RX + UART TX (reuso del TP2) |
| 22 | TOP.V (integración final) |
| 23 | Constraints para Basys 3 |
| 24 | Python: Assembler |
| 25 | Python: Interface (CLI) |
| 26 | Python: Golden Model + metodología de verificación |
| 27 | Programas de prueba (los .asm) + cómo leer el dump |
| 28 | Testbenches (tb_alu, tb_processor) |
| 29 | Cómo simular en Vivado |
| 30 | Cómo sintetizar y bajar a la FPGA |
| 31 | Preguntas de la consigna respondidas |
| 32 | Camino crítico, skew, frecuencia (+ teoría de timing setup/hold) |
| 32-BIS | Métricas de Vivado para la entrega |
| 33 | Posibles extensiones |
| 34 | Troubleshooting / Errores comunes |
| 35 | Apéndice: encoding de instrucciones |
| 36 | IP Cores de Vivado (Block Memory, Clock Wizard) |
| 36-BIS | Notas de estilo Verilog y qué infiere la síntesis |
| 37 | Guía de timing en Vivado paso a paso |
| 38 | Checklist final (con estado de verificación) |
| 39 | **Preguntas de defensa oral (FAQ con respuestas)** |

---

## 2. MATERIAL DE REFERENCIA (TEORÍA VINCULADA)

Todo lo que necesitás ya está en las carpetas de la materia:

| Tema                                             | Dónde está                                                                                          |
|--------------------------------------------------|-----------------------------------------------------------------------------------------------------|
| **Pipeline de 5 etapas**                         | `bibliografia/Computer Organization and Design ... RISC-V Edition.pdf` capítulo 4 (el libro de la materia) |
| **Riesgos: datos, control, forwarding, stalls**  | Mismo libro, sección 4.5 a 4.8. También `tema2-procesadores-seg-nodadoenclase.pdf`                  |
| **Camino de datos por etapa**                    | `teorico/clase3/Clase 3.md` (tus propios apuntes, están muy bien)                                   |
| **ISA RISC-V: formatos e instrucciones**         | `teorico/clase2/Clase 2.md` + `MIPS_Instruction_Set.pdf` (analogía MIPS → RISC-V)                   |
| **FSM (máquinas de estado finitas)**             | `5 - Maquinas de Estado Finitas - 2019.pdf` (la debug unit es una FSM)                              |
| **UART**                                         | `FPGAPrototypingByVerilogExamples.pdf` (Pong Chu, capítulo de UART — tu TP2 usa este diseño)        |
| **FPGA y Vivado**                                | `teorico/clase1/1 - FPGAintro - 2019.pdf` y `2 - Arquitectura FPGAs Xilinx - 2019.pdf`              |
| **TU TP1 (ALU)**                                 | `trabajoPractico/` — la ALU de 8 bits, misma estructura                                            |
| **TU TP2 (UART)**                                | `trabajoPractico2/` — baud rate generator, uart_rx, uart_tx, int_uart_alu                          |

**El libro principal** que seguí para armar el pipeline es Patterson & Hennessy capítulo 4
(RISC-V Edition), que está en `bibliografia/Computer Organization and Design The Hardware
Software Interface [RISC-V Edition]`. Todas las decisiones de forwarding, stall, flush
salen de ahí.

---

## 2B. TEORÍA DE VERDAD (TODO LO QUE HAY QUE ENTENDER, CON NÚMEROS DE ESTE TP)

Esta sección conecta cada concepto teórico con el código real del proyecto. Las
referencias son: tus apuntes `teorico/clase3/Clase 3.md`, Patterson & Hennessy cap. 4
(`bibliografia/...RISC-V Edition`), la consigna (`TRABAJO FINAL 2025.pptx.pdf`) y
Pong Chu para UART.

### 2B.1. ¿Qué es segmentar (pipeline) y por qué 5 etapas?

Un procesador monociclo ejecuta UNA instrucción por ciclo de clock, y el período del
clock tiene que ser tan largo como la instrucción más lenta (load: fetch + decode +
ALU + memoria + write-back). Todas las instrucciones "pagan" el camino más largo.

La segmentación divide el trabajo en etapas separadas por registros (latches), como una
línea de montaje o la lavandería del ejemplo de P&H: mientras una instrucción se
ejecuta (EX), la siguiente se decodifica (ID) y la otra se está buscando (IF).

- **Latencia:** una instrucción individual sigue tardando 5 ciclos en atravesar el
  pipeline (incluso un poco más que el monociclo, por el overhead de los latches).
- **Throughput (lo que importa):** una vez lleno el pipeline, **termina 1 instrucción
  por ciclo**. Speedup ideal = número de etapas (5).

¿Por qué 5 y no 3 u 8? Porque es la división natural del trabajo (la que usa la
consigna y P&H):

| Etapa | Nombre | Qué hace | Módulos de este TP |
|-------|--------|----------|--------------------|
| IF  | Instruction Fetch | Lee imem[PC], calcula PC+4 | `instruction_memory`, PC, sumador |
| ID  | Instruction Decode | Decodifica, lee registros, genera inmediato y control | `control_unit`, `register_file`, `immediate_generator`, `hazard_unit` |
| EX  | Execute | ALU + resolución de saltos | `alu`, `alu_control`, `forwarding_unit` |
| MEM | Memory Access | Lee/escribe memoria de datos | `data_memory` |
| WB  | Write Back | Escribe el resultado en el banco | mux de WB + `register_file` |

Más etapas = más speedup potencial pero más overhead de latches y riesgos más difíciles
de manejar. 5 es el punto dulce didáctico (y el del RISC original de Patterson).

### 2B.2. CPI: el ideal es 1, el real se mide

**CPI (ciclos por instrucción)** = ciclos totales / instrucciones ejecutadas. Ideal
pipeline lleno: CPI = 1. Real: CPI > 1 por stalls y flushes. Fórmula verificada contra
el golden model en los 5 programas:

```
ciclos = N + 3 + stalls (load-use) + 2 × saltos_tomados
```

¿De dónde sale el +3 (llenado)? La instrucción 1 está en IF en el ciclo 0 y llega a WB
en el ciclo 4 → la instrucción N llega a WB en el ciclo N+3. La ejecución se frena
cuando el halt ENTRA al latch MEM/WB, así que el total es N + 3 + penalizaciones.
(Ej.: programa_tb = 10 + 3 + 1 stall = 14 ✓; fibonacci = 77 + 3 + 18 flush = 98 ✓.)

Los números REALES de este diseño (medidos con `pipeline_sim.py`):

| Programa | Instrucciones ejecutadas | Ciclos | CPI | Penalizaciones |
|----------|--------------------------|--------|-----|----------------|
| programa_tb      | 10 | 14 | 1.40 | 1 stall load-use |
| test_aritmetica  | 16 | 19 | 1.19 | ninguna (puro forwarding) |
| test_memoria     | 18 | 21 | 1.17 | ninguna (lw;sw no frena, 17.5) |
| test_saltos      | 25 dinámicas | 44 | 1.76 | 4 bne + 1 beq + jal + j + jalr tomados (8 × 2 ciclos) |
| fibonacci        | 77 dinámicas | 98 | 1.27 | 9 bne tomados (18 ciclos de flush) |

Verificación de fibonacci a mano: 5 (setup) + 10 iter × 7 instr = 75, + lw + halt = 77
instrucciones dinámicas. Ciclos = 77 + 3 (llenado) + 9×2 (9 bne tomados × 2 ciclos de
flush) = 98. ✓ Cuadra exacto. La moraleja teórica: **los branches son lo que más
duele** (2 ciclos cada uno); el forwarding hace que las dependencias de datos comunes
sean gratis.

"Instrucciones dinámicas" = las que realmente se ejecutan contando las repeticiones del
loop (no las 14 líneas estáticas del archivo).

### 2B.3. Los 3 tipos de riesgos (consigna pág. 5) y cómo se resolvieron ACÁ

**a) Estructurales:** dos instrucciones quieren el mismo recurso en el mismo ciclo.
En este diseño casi no existen porque el hardware separa los recursos:
- imem y dmem son memorias DISTINTAS (arquitectura Harvard) → IF y MEM no compiten.
- El banco de registros se lee (ID) y se escribe (WB) en el mismo ciclo: se resuelve
  con el bypass WB→ID (sección 4.6), no con hardware duplicado.
- La imem tiene puerto de escritura para la Debug Unit, pero solo se usa con el
  procesador frenado → nunca hay conflicto real.

**b) De datos (RAW, read-after-write):** usar un dato antes de que esté listo. Es el
riesgo central del TP. Sub-casos y solución de cada uno:

| Caso | Ejemplo | Solución | ¿Stall? |
|------|---------|----------|---------|
| Distancia 1 | `add x1,..; sub ..,x1,..` | Forwarding EX/MEM → EX | No |
| Distancia 2 | `add x1,..; nop; sub ..,x1,..` | Forwarding MEM/WB → EX | No |
| Distancia 3 | `add x1,..; nop; nop; sub ..,x1,..` | Bypass WB→ID en el regfile | No |
| Load-use | `lw x1,..; add ..,x1,..` | Hazard unit: stall 1 ciclo + forwarding | 1 ciclo |
| Load-store | `lw x1,..; sw x1,..` | Forwarding MEM/WB → MEM (store_fwd) | **No** |

¿Por qué el forwarding puede resolver casi todo? Porque el resultado de la ALU ya
EXISTE al final de la etapa EX del productor: está en el latch EX/MEM. No hace falta
esperar a que se escriba en el banco: se "cortocircuita" a la entrada de la ALU del
consumidor. La única excepción es el load: su dato no existe hasta el final de MEM
(hay que esperar a la memoria), y por eso es el único caso que exige stall.

¿Por qué EX/MEM tiene PRIORIDAD sobre MEM/WB? Porque si dos productores seguidos
escriben el mismo registro (`add x1,..; sub x1,..; and ..,x1,..`), el valor válido es
el del más NUEVO (el `sub`), que está en EX/MEM. El de MEM/WB (el `add`) ya es viejo.

**c) De control:** no saber cuál es la próxima instrucción hasta que se resuelve el
salto. Acá se resuelve en EX con **predicción estática "no tomado"**: se asume que el
branch no salta y se sigue buscando secuencialmente. Si se acierta (branch no tomado),
costo 0. Si se erra (salta), las 2 instrucciones que entraron de más se convierten en
burbujas (flush) → penalidad de 2 ciclos. ¿Por qué "no tomado" y no "tomado"? Porque
el target no se conoce hasta EX de todos modos: predecir tomado no ahorraría nada en
este datapath (habría que calcular el target en IF/ID, hardware extra).

Los saltos incondicionales (jal/jalr) son un caso "de control garantizado": siempre se
toman, así que siempre cuestan 2 ciclos.

### 2B.4. Decisiones RISC que hacen todo más simple (de Clase 2)

- **x0 cableado a 0:** leer x0 siempre da 0 y escribirlo se ignora. En el hardware:
  el regfile bloquea `waddr == 0`, y TODAS las unidades de riesgo comparan `rd != 0`
  (si no, un load a x0 generaría stalls y forwardings absurdos). Además habilita
  pseudo-instrucciones: `nop = addi x0,x0,0`, `mv = addi rd,rs,0`, `j = jal x0,off`.
- **Load-store architecture:** solo lb/lh/lw/sb/sh/sw tocan memoria; todo lo demás
  opera entre registros. Por eso la ALU solo existe en EX y la memoria solo en MEM.
- **Instrucciones de 32 bits fijas:** el PC siempre suma 4; los campos rs1/rs2/rd están
  SIEMPRE en los mismos bits → se pueden leer los registros antes de terminar de
  decodificar (lectura de regfile en paralelo con la Control Unit en ID).
- **Little-endian:** el byte bajo va en la dirección baja. `sw x1` con x1=0x12345678
  deja mem[a]=0x78, mem[a+1]=0x56, mem[a+2]=0x34, mem[a+3]=0x12. Por eso `lb 1(x0)`
  después de ese store devuelve 0x56 (¡no 0x34! — era uno de los comentarios
  corregidos de test_memoria).
- **Extensión de signo vs. de ceros:** lb/lh replican el bit de signo del dato leído
  (para representar negativos); lbu/lhu rellenan con ceros. En `data_memory.v`:
  `{{24{mem[a0][7]}}, mem[a0]}` (signo) vs `{24'd0, mem[a0]}` (ceros).

### 2B.5. UART: por qué funciona aunque el baud rate no sea exacto

UART es asíncrono: no hay clock compartido, solo un cable por dirección. La trama es:

```
 idle(1) | START(0) | D0 D1 D2 D3 D4 D5 D6 D7 | STOP(1) | idle...
```

El receptor detecta el flanco de bajada del START y ahí arranca a muestrear. Como no
hay clock compartido, el receptor usa **sobremuestreo 16×** (Pong Chu, cap. 7): el
`s_tick` corre a 19200×16 Hz; espera 8 ticks (la mitad del bit) para verificar que el
START sigue en 0, y después muestrea cada 16 ticks, siempre en el CENTRO de cada bit.
Muestrear en el centro da tolerancia: aunque el baud rate real difiera del nominal,
mientras el desfasaje acumulado en 10 bits sea < medio bit, cada muestra cae dentro
del bit correcto.

Cuentas con los parámetros del TP (`CLOCK_FREQ=50 MHz, BAUD=19200`):
`DIVISOR = 50e6/(19200×16) − 1 = 161` → el tick real es 50e6/162 Hz → baud real =
19290. Error: **+0.47%**. En 10 bits se acumula 4.7% de un bit, muy por debajo del 50%
de tolerancia. Por eso funciona. Con 100 MHz: baud real = 19231, error +0.16%.

**OJO (warning repetido a propósito):** `top.v` trae `CLOCK_FREQ = 50_000_000` porque
tu TP2 andaba con 50 MHz. La Basys 3 tiene oscilador de **100 MHz** (el XDC de ejemplo
lo refleja). Si usás 100 MHz sin cambiar el parámetro, el baud real se duplica
(~38.6k) y la PC (a 19200) recibe basura. Dos soluciones: `CLOCK_FREQ=100_000_000`
en `top.v`, o Clock Wizard a 50 MHz (sección 36).

Velocidad del dump: 78 palabras × 4 bytes × 10 bits/byte ÷ 19200 bps ≈ **163 ms**.

**Ejemplo real — el comando 'L' por el cable.** 'L' = 0x4C = `0100 1100`. UART manda
LSB primero, así que por el pin sale (un bit = 52.08 µs a 19200 bps):

```
idle ... 1 1 | START 0 | 0 0 1 1 0 0 1 0 | STOP 1 | idle ...
                       D0..............D7
                       (0x4C, LSB primero)
```

Tiempos que vas a medir en la práctica (útiles para el informe de métricas):

| Acción | Bytes por UART | Tiempo teórico |
|--------|----------------|----------------|
| `load` de fibonacci (N=14) | 1 cmd + 4 (N) + 56 = 61 | 61 × 10 / 19200 ≈ **32 ms** |
| `dump` completo (78 palabras) | 312 | **163 ms** |
| `step` (comando + dump) | 1 + 312 | ≈ **163 ms** por paso |
| Ejecución de fibonacci en la FPGA @50 MHz | — | 98 ciclos × 20 ns ≈ **2 µs** |

La conclusión es linda: **la ejecución es ~80.000 veces más rápida que la
comunicación**. La UART es el cuello de botella del sistema completo (y por eso el
diseño manda el dump solo cuando se pide, no en cada ciclo).

### 2B.6. La Debug Unit es una FSM de Moore

Teoría de `5 - Maquinas de Estado Finitas - 2019.pdf`: una FSM = estados + registro de
estado + lógica de próximo estado + lógica de salida. La Debug Unit tiene 9 estados
(IDLE, LOAD_N, LOAD_DATA, RUN_CONT, STEP, DUMP_LATCH, DUMP_SEND, DUMP_WAIT, RESET) y
sus salidas (`clock_enable`, `imem_we`, `tx_start`, `proc_reset`...) dependen SOLO del
estado actual → **Moore** (no Mealy, que dependería también de las entradas). Ventaja
para este diseño: las salidas están registradas y son limpias (sin glitches
combinacionales hacia el procesador). El precio: 1 ciclo de latencia de reacción — es
exactamente el "ciclo extra" del drenado del HALT explicado en la sección 18.3.

Las UART RX/TX del TP2 también son FSMs (4 estados: IDLE/START/DATA/STOP) — ya las
tenías probadas, por eso se reusaron sin tocar.

### 2B.7. La ecuación de rendimiento (la cuenta que cierra todo)

De la intro de tus apuntes de Clase 3: el tiempo que tarda un programa es

```
T_programa = N_instrucciones × CPI × T_clock
```

El **compilador/ISA** determina N; la **implementación** determina CPI y T_clock.
Con los números de fibonacci @50 MHz (T_clock = 20 ns):

```
T = 77 instr × 1.27 CPI × 20 ns = 98 ciclos × 20 ns ≈ 1.96 µs
```

**¿Por qué segmentar si el CPI empeora?** Comparativa monociclo vs pipeline para el
mismo programa:

| | Monociclo | Pipeline (este TP) |
|---|-----------|--------------------|
| Ciclos | 77 (1 por instr) | 98 (llenado + penalizaciones) |
| T_clock | LARGO: tiene que cubrir las 5 etapas de una (estimemos ~25-30 ns) | CORTO: solo la etapa más lenta (~12-20 ns) |
| Tiempo total | 77 × ~27 ns ≈ 2.1 µs | 98 × 20 ns ≈ 1.96 µs |
| Con programas largos | N × 27 ns | ≈ N × 20 ns (CPI→1) |

El pipeline gana porque el recorte del T_clock (~5×) compensa con creces el aumento de
ciclos, y la ventaja crece cuanto más largo es el programa (el llenado se amortiza).
(Los ns del monociclo son una estimación para la comparación conceptual; los del
pipeline salen del timing report real, sección 32.)

### 2B.8. De tu programa al silicio: la cadena completa (Clase 2)

Tus apuntes de Clase 2 describen la cadena clásica: **C → compilador → assembly →
assembler → lenguaje máquina → memoria → procesador**. En este TP la cadena es la
misma, acortada a mano:

```
vos escribís el .asm        <- rol del programador (y del compilador si escribieras C)
assembler.py                <- rol del ASSEMBLER: traduce mnemónicos + resuelve
                               etiquetas (como un linker de 1 solo archivo, con
                               direcciones absolutas desde 0)
interface.py + UART         <- rol del LOADER: carga el binario en memoria
processor.v                 <- la máquina que ejecuta
```

**Precisión sobre el ISA:** RV32I completo tiene 47 instrucciones base. Este TP
implementa **37 + halt** (las que pide la consigna): 10 R-type, 9 I-ALU, 5 loads,
3 stores, 2 branches, jal, jalr, lui, + halt (opcode de ecall reusado). Quedan fuera
(a propósito): `auipc`, `blt/bltu/bge/bgeu`, `fence`, `ecall/ebreak` reales y los
CSR. Detalle fino: los accesos **desalineados** (ej. `lw` a una dirección no múltiplo
de 4) en este diseño funcionan naturalmente porque la dmem es un array de bytes; en
RV32I real no están garantizados (pueden trap o emulación). No afecta a los programas
de prueba, que son alineados.

---

## 3. ARQUITECTURA GENERAL (BIG PICTURE)

```
+---------------------------+     UART      +------------------+
|    PC (Python)            | <===========> |     FPGA          |
|                           |   19200 baud  |                  |
|  assembler.py  ---> .hex  |               |  TOP.V           |
|  interface.py  CLI/TUI    |               |  |               |
+---------------------------+               |  +- uart_rx      |
                                            |  +- uart_tx      |
                                            |  +- baud_gen     |
                                            |  +- DEBUG UNIT   |
                                            |  +- PROCESSOR ---|
                                            |     IF-ID-EX-    |
                                            |     MEM-WB       |
                                            +------------------+
```

**Flujo de trabajo (FPGA):**
1. Escribís tu programa en ensamblador (`.asm`)
2. `interface.py` lo ensambla en memoria (usa `assembler.py` internamente; NO hace
   falta generar el `.hex` — ese archivo solo existe para la simulación, ver 3-BIS)
3. `interface.py` manda las instrucciones ya codificadas, byte por byte, por UART a
   la FPGA (comando `load`)
4. La **Debug Unit** recibe los bytes, los escribe en la memoria de instrucciones
5. Con `run` o `step`, la Debug Unit habilita el avance del procesador (clock_enable)
6. Al terminar (HALT), la Debug Unit lee registros, memoria y latches, y manda todo por UART
7. `interface.py` recibe el dump y lo muestra formateado

**Flujo de simulación (sin FPGA):** `assembler.py` genera `program.hex` → el
testbench lo carga con `$readmemh` → corre solo → verifica resultados.

---

## 3-BIS. ¿POR QUÉ HAY UN CÓDIGO EN .ASM Y OTRO EN .HEX? (LA MISMA COSA EN DOS FORMATOS)

Pregunta frecuente al mirar la carpeta `sim/`: hay un `programa_tb.asm` y un
`program.hex` que parecen "dos códigos distintos". **No son dos programas: son el
MISMO programa en dos representaciones distintas**, en dos puntos del flujo:

```
 programa_tb.asm  --[assembler.py]-->  program.hex  --[$readmemh]-->  imem (simulación)
 (lo escribís vos,     (traducción      (ceros y unos en texto,
  legible por humanos)  automática)      legible por la máquina)
```

| Archivo | Qué es | Quién lo produce | Quién lo consume |
|---------|--------|------------------|------------------|
| `.asm`  | **Código fuente**: instrucciones RISC-V en texto (`addi x1, x0, 5`), con comentarios y etiquetas | Vos, a mano | El assembler (`assembler.py`) |
| `.hex`  | **Lenguaje máquina**: cada línea es UNA instrucción ya codificada en 32 bits, escrita en hexadecimal (`00500093`) | `assembler.py` | El testbench de Verilog (`$readmemh`) y/o la interfaz para mandarla por UART |

Ejemplo real (primera línea de cada archivo):

```
programa_tb.asm:   addi x1, x0, 5
program.hex:       00500093        <- la MISMA instrucción, ya codificada
```

Cómo se verifica a mano que `00500093` es `addi x1, x0, 5` (formato I-type,
sección 35): `imm=0x005 | rs1=00000 | funct3=000 | rd=00001 | opcode=0010011`
→ `0000 0000 0101 0000 0000 0000 1001 0011` = `0x00500093`. ✓

**Regla de oro:** el `.asm` se edita, el `.hex` se REGENERA. Nunca edites el
`.hex` a mano: si cambiás el programa, volvés a correr
`python assembler.py programa_tb.asm` y listo.

**¿Y en la FPGA hace falta el `.hex`? NO.** En la FPGA el `.hex` no se usa:
`interface.py` ensambla el `.asm` en memoria (llamando a `assembler.assemble()`)
y manda los bytes directo por UART con el comando `load`. El `.hex` existe
**solamente para la simulación en Vivado**, porque el testbench
(`tb_processor.v`) precarga la memoria de instrucciones con
`$readmemh("program.hex", ...)` y ese comando lee un archivo de texto en hex.
Resumen:

| Camino | Formato que viaja |
|--------|-------------------|
| Simulación (testbench) | `.asm` → `assembler.py` → `program.hex` → `$readmemh` |
| FPGA real (Basys 3)   | `.asm` → `assembler.py` (dentro de `interface.py`) → bytes por UART → Debug Unit → imem |

Por eso hay "un código en .hex y otro en .asm": son dos vistas del mismo
programa, una para humanos y otra para el hardware.

---

## 4. DECISIONES DE DISEÑO (TODAS, CON JUSTIFICACIÓN)

La consigna pide explícitamente documentar las decisiones. Estas son todas las que tomé y por qué:

### 4.1. Clock enable en vez de clock gating

**Decisión:** El clock de la placa va directo a todos los módulos. El avance del datapath se
controla con una señal `clock_enable` que maneja la Debug Unit.

**Por qué:** "El clock no debe verse intervenido en ninguna parte del proyecto" (consigna).
Si usáramos un clock gater (BUFGCE de Xilinx), el clock pasaría por lógica y podría generar
skew. `clock_enable` es la forma correcta: los latches del pipeline solo se actualizan cuando
`clock_enable = 1`, pero el clock físico no se toca. Esto se hace con un `if (enable)` dentro
del `always @(posedge clk)` de cada latch.

### 4.2. Saltos y branches resueltos en EX

**Decisión:** Tanto beq/bne como jal/jalr se resuelven en la etapa EX. Penalidad: 2 ciclos
(predicción: no tomado).

**Por qué:**
- Es uniforme: toda la lógica de salto está en un solo lugar.
- La ALU ya está haciendo la comparación (SUB para beq/bne, ADD para jalr), así que los
  forwarding de operandos se aplican automáticamente.
- Es lo que hace Patterson & Hennessy en la versión básica del pipeline MIPS.
- **Alternativa considerada:** resolver en ID (penalidad de 1). Requiere meter un comparador
  y forwarding en ID, suma complejidad para poca ganancia. Para este TP la performance no
  importa, la simplicidad sí.

### 4.3. Forwarding EX/MEM → EX y MEM/WB → EX

**Decisión:** Dos niveles de forwarding con prioridad a EX/MEM (el más reciente).

**Por qué:** Es el esquema estándar de P&H. Cubre:
- `add x1, x2, x3; sub x4, x1, x5` → forward EX/MEM
- `add x1, x2, x3; nop; sub x4, x1, x5` → forward MEM/WB

### 4.4. Forwarding MEM/WB → MEM (dato de store) — y por qué lw;sw NO frena

**Decisión:** El dato del store se forwardea DESDE MEM/WB hacia la etapa MEM, además del
forwarding en EX. Y la hazard unit **no** frena cuando un store usa como DATO el registro
de un load inmediatamente anterior.

**Por qué:** La clave está en *cuándo* se necesita cada operando de un store:
- La **dirección** (rs1 + imm) se calcula en EX → rs1 se necesita en EX → si depende de un
  load, SÍ hay stall (caso load-use normal).
- El **dato** a guardar (rs2) no se usa en EX: recién se escribe en memoria durante MEM.
  Entonces no hace falta tenerlo en EX.

Caso `lw x1, 0(x2); sw x1, 4(x3)` pegados: el sw entra a EX cuando el lw está en MEM. El
forwarding EX/MEM→EX le daría la *dirección* del load (dato equivocado), pero no importa:
ese valor viaja en el latch EX/MEM y al ciclo siguiente, cuando el sw está en MEM y el lw
ya está en WB, `store_fwd` detecta `wb_rd == ex_mem_rs2` y pisa el dato con el valor
correcto leído de memoria. **Resultado: `lw;sw` pegados funcionan SIN ningún stall**
(más rápido que el esquema básico de P&H, que frena 1 ciclo). Verificado: `test_memoria`
corre en 21 ciclos con mem[12] = 0x12345678 correcto.

### 4.5. Stall de 1 ciclo por load-use (solo cuando el operando se usa en EX)

**Decisión:** Si una instrucción en EX es un load y la instrucción en ID usa su rd **en la
etapa EX**, se congela el pipeline 1 ciclo.

**Por qué:** El dato del load recién está disponible al final de la etapa MEM. La instrucción
que lo necesita como operando de la ALU en EX no puede esperar: tiene que frenarse. La
hazard unit lo detecta y genera:
- PC congelado
- IF/ID congelado (retiene la instrucción dependiente)
- ID/EX ← burbuja (NOP)

Después del stall, el forwarding MEM/WB → EX entrega el dato correcto.

**Qué cuenta como "usa en EX":** rs1 se usa en EX en R, I, loads, stores y branches (no en
jal/lui: esos bits son inmediato → no se comparan, evitando stalls falsos). rs2 se usa en
EX solo en R-type y branches (en I-type es inmediato; en stores no se usa en EX, ver 4.4).

### 4.6. Bypass WB → ID en el banco de registros

**Decisión:** El banco de registros devuelve `wdata` cuando `we && waddr == raddr` (bypass),
incluso en el mismo ciclo que se está escribiendo.

**Por qué:** Sin bypass, una instrucción en WB y otra en ID a 3 instrucciones de distancia
leería el valor viejo. Forwarding desde MEM/WB a EX cubre distancias 1 y 2, pero la distancia
3 (WB vs ID en el mismo ciclo) no la cubre nadie. El bypass interno del regfile lo resuelve
sin necesidad de lógica extra. Es la alternativa correcta a "escribir en el flanco negativo"
(que usaría dos dominios de clock, problemático en FPGA).

### 4.7. HALT viaja por el pipeline hasta WB, luego se drena

**Decisión:** HALT es una instrucción real (opcode 1110011 = ecall, reusado). Cuando se
decodifica en ID, se congela el PC y se mata la instrucción que venía en IF (IF/ID ← NOP).
El HALT avanza por EX → MEM → WB como un NOP con flag halt=1. Cuando llega a WB, el
pipeline está vacío (todas las etapas son burbujas/NOPs) y se activa `halt_done`.

**Por qué:** "Es necesario que el pipeline quede vacío al momento de terminar la ejecución"
(consigna). Si parás de golpe, las instrucciones en vuelo no terminan de escribir sus
resultados. El drenado garantiza que todo lo anterior a HALT completó normalmente.

### 4.8. Memoria de instrucciones con puerto de escritura (carga por debug)

**Decisión:** La imem tiene un puerto de lectura asincrónica para el procesador (en IF) y un
puerto de escritura sincrónica para la Debug Unit. No se necesita dual-port: la Debug Unit
solo escribe cuando el procesador está frenado.

**Por qué:** La consigna pide cargar el programa por UART sin resintetizar. Una memoria
con puerto de escritura dedicado permite esto. Para profundidades chicas (256 palabras
= 1 KB), Vivado lo implementa con distributed RAM (LUTRAM) — escritura sincrónica +
lectura asincrónica, justo el patrón necesario. No se necesita dual-port BRAM porque
**nunca hay acceso simultáneo** procesador/Debug Unit (análisis completo en sección 36).

### 4.9. Memoria de datos byte-addressable

**Decisión:** La dmem se implementa como un array de bytes (`reg [7:0] mem[0:1023]`). Las
escrituras (sb/sh/sw) escriben 1, 2 o 4 bytes. Las lecturas (lb/lh/lw/lbu/lhu) leen y
extienden signo/cero según funct3.

**Por qué:** RISC-V usa direccionamiento por byte. Las instrucciones lw/sw acceden a bytes
consecutivos en little-endian. Un array de bytes es lo más natural en Verilog.

### 4.10. Assembler en Python (dos pasadas)

**Decisión:** El assembler es un script Python separado, no parte del hardware.

**Por qué:** La consigna pide "un mecanismo para traducir instrucciones a lenguaje máquina
para ser enviados al procesador". Hacerlo en Python es más mantenible y permite incluir
pseudo-instrucciones (li, mv, j, ret, nop) que hacen más fácil escribir programas de prueba.

### 4.11. Dump de 78 palabras de 32 bits

**Decisión:** El dump incluye 32 registros + 32 palabras de memoria de datos + 14 palabras
de PC y latches = 78 palabras × 4 bytes = 312 bytes por dump.

**Por qué:** La consigna pide mostrar: "contenido de los 32 registros, contenido de los
latches intermedios, contenido de la memoria de datos usada". Con 78 palabras cubrimos todo
y a 19200 baud el dump tarda ~160 ms. Es aceptable.

---

## 5. MÓDULO: ALU (alu.v) — 32 bits, 10 operaciones + PASS_B

La ALU de este TP es más grande que la del TP1 (que era de 8 bits). Acá es de 32 bits y
soporta todas las operaciones del set de instrucciones pedido:

| Código (4 bits) | Operación | Usada por |
|-----------------|-----------|-----------|
| 0000 (ADD)      | A + B     | loads, stores, add, addi, jalr |
| 0001 (SUB)      | A - B     | sub, beq, bne |
| 0010 (AND)      | A & B     | and, andi |
| 0011 (OR)       | A \| B    | or, ori |
| 0100 (XOR)      | A ^ B     | xor, xori |
| 0101 (SLL)      | A << B[4:0] | sll, slli |
| 0110 (SRL)      | A >> B[4:0] | srl, srli |
| 0111 (SRA)      | A >>> B[4:0] (aritm.) | sra, srai |
| 1000 (SLT)      | A < B (signed) | slt, slti |
| 1001 (SLTU)     | A < B (unsigned) | sltu, sltiu |
| 1010 (PASS_B)   | B | lui |

**PASS_B** es exclusiva para `lui`: la ALU deja pasar el inmediato (que ya está formateado
por el immediate generator con los 12 bits bajos en 0) directamente al resultado.

La salida `out_zero` se usa para los branches: en beq/bne la ALU hace SUB; si el resultado
es 0, los registros eran iguales.

**Fragmento clave:**
```verilog
always @(*) begin
    case (in_op)
        ALU_ADD:    out_result = in_a + in_b;
        ALU_SUB:    out_result = in_a - in_b;
        ...
        ALU_SRA:    out_result = $signed(in_a) >>> in_b[4:0];
        ALU_SLT:    out_result = ($signed(in_a) < $signed(in_b)) ? 32'd1 : 32'd0;
        ALU_PASS_B: out_result = in_b;
    endcase
end
assign out_zero = (out_result == 32'd0);
```

---

## 6. MÓDULO: ALU CONTROL (alu_control.v)

Traduce el código `alu_op` de la Control Unit (3 bits) + funct3 + funct7[5] al código de
operación de 4 bits que entiende la ALU.

**Tabla de alu_op → significado:**

| alu_op | Significado |
|--------|-------------|
| 000    | ADD (loads, stores, jalr: calcular dirección) |
| 001    | SUB (branches: comparar restando) |
| 010    | R-type: decodificar funct3 + funct7[5] |
| 011    | I-type: decodificar funct3 (+ funct7[5] para shifts) |
| 100    | PASS_B (lui) |

**Por qué 3 bits para alu_op y no 2 como P&H:** P&H usa 2 bits y LUI se maneja con lógica
extra. Con 3 bits tenemos un código dedicado para LUI y queda más limpio. Es una desviación
mínima del libro.

**Caso R-type funct3=000:** funct7[5] distingue ADD (0) de SUB (1).
**Caso I-type funct3=000:** es ADDI, siempre ADD (el "funct7" son bits del inmediato, no del funct).
**Caso shifts (funct3=101):** funct7[5] distingue SRL (0) de SRA (1), tanto para tipo R como I.

---

## 7. MÓDULO: CONTROL UNIT (control_unit.v)

El "cerebro" de la etapa ID. Recibe el opcode (7 bits) y devuelve TODAS las señales de
control. Cualquier opcode que no esté en la tabla sale como NOP (todo en 0). Esto es
importante para la pregunta "qué pasa si no hay HALT en la memoria" (ver sección 31).

**Tabla completa de señales:**

| Instrucción | opcode  | alu_op | alu_src | mem_read | mem_write | reg_write | mem_to_reg | branch | jump | is_jalr | halt |
|-------------|---------|--------|---------|----------|-----------|-----------|------------|--------|------|---------|------|
| R-type      | 0110011 | 010    | 0       | 0        | 0         | 1         | 00         | 0      | 0    | 0       | 0    |
| I-type ALU  | 0010011 | 011    | 1       | 0        | 0         | 1         | 00         | 0      | 0    | 0       | 0    |
| Load        | 0000011 | 000    | 1       | 1        | 0         | 1         | 01         | 0      | 0    | 0       | 0    |
| Store       | 0100011 | 000    | 1       | 0        | 1         | 0         | --         | 0      | 0    | 0       | 0    |
| Branch      | 1100011 | 001    | 0       | 0        | 0         | 0         | --         | 1      | 0    | 0       | 0    |
| jal         | 1101111 | --     | --      | 0        | 0         | 1         | 10         | 0      | 1    | 0       | 0    |
| jalr        | 1100111 | 000    | 1       | 0        | 0         | 1         | 10         | 0      | 1    | 1       | 0    |
| lui         | 0110111 | 100    | 1       | 0        | 0         | 1         | 00         | 0      | 0    | 0       | 0    |
| HALT        | 1110011 | --     | --      | 0        | 0         | 0         | --         | 0      | 0    | 0       | 1    |
| default     | *       | 000    | 0       | 0        | 0         | 0         | 00         | 0      | 0    | 0       | 0    |

`mem_to_reg = 00` → WB escribe el resultado de la ALU.
`mem_to_reg = 01` → WB escribe el dato leído de memoria (loads).
`mem_to_reg = 10` → WB escribe PC+4 (jal y jalr guardan la dirección de retorno).

Los `--` son don't care porque otras señales los anulan (ej: jal no usa la ALU pero
mem_to_reg=10 ignora el resultado igual).

---

## 8. MÓDULO: IMMEDIATE GENERATOR (immediate_generator.v)

Las instrucciones RISC-V tienen los bits del inmediato "revueltos" en el encoding (sobre
todo B y J). Este módulo los reordena y extiende el signo para producir un inmediato de 32
bits limpio.

**Reordenamiento por formato:**

| Formato | De la instrucción | Inmediato de 32 bits |
|---------|-------------------|---------------------|
| I-type  | imm[11:0] = instr[31:20] | `{{20{instr[31]}}, instr[31:20]}` |
| S-type  | imm[11:5] = instr[31:25], imm[4:0] = instr[11:7] | `{{20{s}}, instr[31:25], instr[11:7]}` |
| B-type  | imm[12\|10:5\|4:1\|11] desordenados | `{{19{s}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0}` |
| U-type  | imm[31:12] = instr[31:12] | `{instr[31:12], 12'b0}` |
| J-type  | imm[20\|10:1\|11\|19:12] desordenados | `{{11{s}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0}` |

**Nota sobre B-type:** el bit 0 del offset siempre es 0 (las instrucciones son de 2 bytes
mínimo en RV32I comprimido, y de 4 bytes en el set base). El generador lo fuerza a 0.

**Nota sobre J-type:** ídem, el LSB es 0 por alineación.

---

## 9. MÓDULO: REGISTER FILE (register_file.v) — Banco de 32 registros

**Características:**
- 32 registros de 32 bits. x0 siempre devuelve 0 y nunca se escribe.
- 2 puertos de lectura asincrónica (rs1, rs2 para ID).
- 1 puerto de escritura sincrónica (desde WB, gated con `clock_enable`).
- 1 puerto de lectura extra asincrónico para la Debug Unit.
- **Bypass WB → ID:** si estás escribiendo un registro y al mismo tiempo lo estás leyendo
  (write-back y decode en el mismo ciclo), la lectura devuelve el dato que se está
  escribiendo, no el valor viejo del array.

**Fragmento del bypass:**
```verilog
assign rdata1 = (raddr1 == 5'd0)              ? 32'd0 :
                (we && (waddr == raddr1))     ? wdata : regs[raddr1];
```

Esto resuelve el riesgo de distancia 3 (productor en WB, consumidor en ID) sin necesidad de
forwarding extra ni de escribir en flanco negativo del clock.

---

## 10. MÓDULO: INSTRUCTION MEMORY (instruction_memory.v)

256 palabras de 32 bits (1 KB). Direccionable por palabra: `pc[9:2]` indexa la memoria.

**Dos puertos:**
- **Procesador (IF):** lectura asincrónica con la dirección del PC.
- **Debug Unit:** escritura sincrónica. La Debug Unit solo escribe cuando el procesador está
  frenado (`clock_enable = 0`), así que no hay conflicto.

**En simulación** se puede precargar con `$readmemh("program.hex", mem)` en el initial block
del módulo. En la FPGA, la carga es por UART. En el testbench (`tb_processor.v`) se usa
`$readmemh` dentro del testbench apuntando al array.

---

## 11. MÓDULO: DATA MEMORY (data_memory.v) — Byte-addressable, little-endian

1024 bytes (1 KB). Indexada por byte. Las direcciones se enmascaran con el ancho real de la
memoria para evitar accesos fuera de rango (útil en simulación y seguro en hardware).

**Escrituras:**
- `sb`: escribe 1 byte en `mem[a]`
- `sh`: escribe 2 bytes en `mem[a]` y `mem[a+1]`
- `sw`: escribe 4 bytes en `mem[a]`..`mem[a+3]`

**Lecturas:**
- `lb`: lee 1 byte y extiende signo
- `lbu`: lee 1 byte y extiende con ceros
- `lh`: lee 2 bytes y extiende signo
- `lhu`: lee 2 bytes y extiende con ceros
- `lw`: lee 4 bytes

**Little-endian:** el byte menos significativo está en la dirección más baja. RISC-V es
little-endian, igual que x86.

**Puerto de debug:** lectura de palabra alineada (4 bytes consecutivos) para el dump.

**IMPORTANTE — Escritura gateada con clock_enable:** la escritura solo ocurre si
`mem_write && clock_enable`. Cuando la Debug Unit frena el procesador, las escrituras
pendientes se completan y después no se generan nuevas. Sin el gate, un store que queda
"atascado" en MEM escribiría lo mismo en cada ciclo de clock (idempotente, pero más limpio
gatearlo).

---

## 12. MÓDULOS: LATCHES DEL PIPELINE (if_id.v, id_ex.v, ex_mem.v, mem_wb.v)

Cada latch separa dos etapas. Son registros que se actualizan en el flanco positivo del
clock, solo si `enable = 1`. La señal `enable` viene de `clock_enable` y de la lógica de
stall/flush.

### 12.1. IF/ID

**Campos:** PC, PC+4, instrucción de 32 bits.

**Flush:** cuando `flush = 1` (salto tomado o HALT en ID), el latch carga un NOP
(`addi x0, x0, 0` = `0x00000013`).

**Enable:** `clock_enable && !stall`. Durante un stall por load-use, IF/ID retiene su valor.

### 12.2. ID/EX

**Campos:** TODAS las señales de control + datos (rs1_data, rs2_data, imm, PC, PC+4, funct3,
funct7_5, rd, rs1, rs2).

**Flush:** cuando `flush = 1` (pc_src o stall), el latch carga una "burbuja": todas las
señales de control en 0 (equivale a un NOP). Los datos pueden ser cualquier cosa, no importa
porque los controles en 0 impiden escrituras en registros o memoria.

### 12.3. EX/MEM

**Campos:** resultado de ALU, dato para store (ya forwardeado), rs2 (para el forwarding
MEM → MEM), rd, PC+4, funct3, señales de control de MEM y WB, halt.

**SIN flush.** Aunque la instrucción en EX sea un salto tomado, TIENE que seguir viajando:
- Un `jal` necesita que PC+4 llegue a WB para escribirse en rd (dirección de retorno).
- Un branch tomado no hace nada en MEM/WB (sus controles ya están en 0 porque es B-type),
  pero no hay razón para matarlo; dejar que fluya es más simple.

### 12.4. MEM/WB

**Campos:** resultado de ALU, dato de memoria, PC+4, rd, reg_write, mem_to_reg, halt.

**halt_done** se activa cuando MEM/WB contiene halt=1. En ese momento, todas las etapas
anteriores ya son burbujas (el pipeline se drenó) y la ejecución terminó.

---

## 13. MÓDULO: HAZARD DETECTION UNIT (hazard_unit.v)

Detecta el **load-use hazard**, que es el único riesgo que el forwarding NO puede resolver.

**Condición:** La instrucción en EX es un load (`id_ex_mem_read = 1`) Y su registro destino
(`id_ex_rd`) es usado **en EX** como fuente por la instrucción en ID.

**Señales `uses_rs1` / `uses_rs2`:** evitan falsos positivos y stalls innecesarios:
- `uses_rs1 = 0` para jal y lui (los bits [19:15] son inmediato, no un registro).
- `uses_rs2 = 1` solo para R-type y B-type. En I-type los bits [24:20] son inmediato;
  en S-type el rs2 es el dato del store, que NO se usa en EX (lo resuelve el forwarding
  MEM/WB → MEM, sección 4.4).
- Además se exige `id_ex_rd != 0`: un load a x0 nunca genera stall (x0 no se escribe).

**Qué genera:**
- `stall = 1` → el processor.v congela el PC y el latch IF/ID, y carga una burbuja en ID/EX.

**Por qué 1 solo ciclo de stall basta:** después del stall, la instrucción en ID pasa a EX y
el load ya está en WB. El forwarding MEM/WB → EX entrega el dato cargado. Ver sección 17
para el timing exacto.

---

## 14. MÓDULO: FORWARDING UNIT (forwarding_unit.v)

Compara los registros fuente en EX (`id_ex_rs1`, `id_ex_rs2`) con los registros destino en
EX/MEM y MEM/WB. Si hay match Y el productor va a escribir el registro (`reg_write = 1`) Y
el registro no es x0:

| forward_x | Fuente        |
|-----------|---------------|
| 00        | Banco de registros (valor en ID/EX) |
| 01        | MEM/WB (valor más "viejo") |
| 10        | EX/MEM (valor más "nuevo", tiene PRIORIDAD) |

**Prioridad de EX/MEM:** si dos instrucciones consecutivas escriben el mismo registro (ej:
`add x1, ...; sub x1, ...; add x3, x1, ...`), la tercera instrucción debe tomar el valor del
`sub` (más reciente), no del `add` (ya obsoleto). EX/MEM tiene prioridad sobre MEM/WB.

**La forwarding unit es puramente combinacional.** No tiene estado, solo compara campos de
los latches.

---

## 15. PROCESSOR.V — EL PIPELINE COMPLETO CABLEADO

Este es el módulo principal. Conecta todos los anteriores. No voy a repetir las 300 líneas
de código, pero voy a explicar cómo fluye cada cosa.

### 15.1. Estructura general

```
                +-------+     +------+     +------+     +------+     +------+
  PC ---> IMEM -| IF/ID |--->-|  ID  |--->-| ID/EX|--->-|  EX  |--->-| EX/MEM|-...
                +-------+     +------+     +------+     +------+     +------+
                                  |                        |
                            REGFILE + CTRL            FWD + ALU + BRANCH
                                  |                        |
                            HAZARD UNIT              FLUSH + PC_SRC
```

### 15.2. Etapa IF

```verilog
assign next_pc = pc_src ? jump_target : pc_plus4;
assign pc_enable = clock_enable && !stall && (!halt_in_id || pc_src);
```

El PC avanza a PC+4 normalmente. Si hay un salto tomado (`pc_src`), se carga el
`jump_target` (calculado en EX). Si hay HALT en ID, el PC se congela (salvo que haya un
salto tomado — el salto tiene prioridad porque el HALT secuencial se flushea).

**La imem se lee asincrónicamente:** `assign instr = mem[pc[AW+1:2]]`. No hay latencia de
lectura.

### 15.3. Etapa ID

Se decodifica la instrucción:
- Campos rs1, rs2, rd, funct3, funct7
- Control Unit genera las señales
- Immediate Generator produce el inmediato
- Register File lee rs1 y rs2 (con bypass WB)
- Hazard Unit decide si hay stall

El latch IF/ID se actualiza con:
- **enable:** `clock_enable && !stall` (se retiene durante stall)
- **flush:** `pc_src || halt_in_id` (se carga NOP si hay salto o HALT)

### 15.4. Etapa EX

**Forwarding mux:**
```verilog
assign alu_a = (forward_a == 2'b10) ? ex_mem_alu_result :
               (forward_a == 2'b01) ? wb_write_data    : id_ex_rs1_data;
assign fwd_b = (forward_b == 2'b10) ? ex_mem_alu_result :
               (forward_b == 2'b01) ? wb_write_data    : id_ex_rs2_data;
assign alu_b = id_ex_alu_src ? id_ex_imm : fwd_b;
```

**Branch resolution:**
```verilog
assign take_branch = id_ex_branch &&
    (id_ex_funct3[0] ? !alu_zero : alu_zero);    // bne invierte la condición
assign pc_src = take_branch || id_ex_jump;
assign jump_target = id_ex_is_jalr ? {alu_result[31:1], 1'b0} : pc_imm_target;
```

El latch ID/EX se actualiza con:
- **enable:** `clock_enable`
- **flush:** `pc_src || stall` → burbuja

### 15.5. Etapa MEM

```verilog
assign store_fwd = wb_reg_write && (wb_rd != 0) && (wb_rd == ex_mem_rs2);
assign store_data = store_fwd ? wb_write_data : ex_mem_rs2_data;
```

La memoria de datos recibe `store_data` (que puede venir forwardeado de WB) y
`ex_mem_alu_result` como dirección. Lee o escribe según `mem_read`/`mem_write` con el
formato indicado por `funct3`.

### 15.6. Etapa WB

```verilog
assign wb_write_data = (mem_wb_mem_to_reg == 2'b00) ? mem_wb_alu_result :
                       (mem_wb_mem_to_reg == 2'b01) ? mem_wb_mem_data  :
                                                      mem_wb_pc_plus4;
```

El dato que vuelve al banco de registros es:
- resultado de ALU (R, I, U)
- dato de memoria (loads)
- PC+4 (jal, jalr: dirección de retorno)

### 15.7. Mux de debug

Un mux enorme que según `debug_addr` (8 bits, 0..77) devuelve uno de los 78 valores. Este
es el que usa la Debug Unit para leer el estado del procesador.

---

## 15-BIS. CÓMO SE ENGANCHAN LAS SEÑALES DE ENABLE Y FLUSH EN EL PROCESSOR.V

Esta es la parte más delicada del diseño. Si te equivocás acá, el pipeline no avanza, o
avanza de más, o se saltea instrucciones.

### Señales que controlan el avance:

| Señal | Quién la genera | Cuándo se activa |
|-------|----------------|------------------|
| `clock_enable` | Debug Unit | 1 en continuo, pulso de 1 ciclo en step |
| `stall` | Hazard Unit | Load seguido de uso en ID |
| `halt_in_id` | Processor (ID) | Instrucción con opcode 1110011 en IF/ID |
| `pc_src` | Processor (EX) | Branch tomado o jump (jal/jalr) |

### Cómo se combinan en cada latch:

**PC:**
```verilog
assign pc_enable = clock_enable && !stall && (!halt_in_id || pc_src);
```
El PC avanza si hay clock_enable, no hay stall, y (no hay halt O hay salto tomado).
El `pc_src` tiene prioridad sobre `halt_in_id` porque si un jalr está en EX mientras
un HALT está en IF/ID, el jalr debe poder redirigir el PC (el HALT está en el camino
secuencial que se flushea).

**IF/ID:**
```verilog
assign if_id_enable = clock_enable && !stall;
assign if_id_flush  = pc_src || halt_in_id;
```
- `enable`: se congela durante stall (retiene la instrucción).
- `flush`: carga NOP cuando hay salto tomado o HALT en ID.
- Si hay stall, `enable=0` → se retiene, `flush` no importa porque no se actualiza.
- Si no hay stall, `enable=1` → si `flush=1`, carga NOP; si no, carga la instrucción de IF.

**ID/EX:**
```verilog
assign id_ex_flush = pc_src || stall;
```
- `enable` es solo `clock_enable` (siempre que el clock avanza, ID/EX se actualiza).
- `flush`: burbuja si hay salto (mata la instrucción que venía atrás) o stall (inyecta
  burbuja para que el load avance).
- NOTA: `halt_in_id` NO flushea ID/EX. El HALT debe ENTRAR a ID/EX y viajar por el pipeline.

**EX/MEM y MEM/WB:**
```verilog
// enable = clock_enable solamente. Sin flush.
```
Cuando el pipeline está frenado (`clock_enable=0`), estas etapas retienen su valor.

### Tabla de verdad para IF/ID y ID/EX:

| clock_enable | stall | pc_src | halt_in_id | IF/ID recibe | ID/EX recibe |
|-------------|-------|--------|------------|-------------|-------------|
| 0 | X | X | X | retenido | retenido |
| 1 | 1 | 0 | 0 | retenido | burbuja |
| 1 | 1 | 0 | 1 | retenido | burbuja |
| 1 | 0 | 1 | 0 | NOP | burbuja |
| 1 | 0 | 1 | 1 | NOP | burbuja |
| 1 | 0 | 0 | 1 | NOP | instrucción (HALT) |
| 1 | 0 | 0 | 0 | normal | normal |

**Caso stall + halt_in_id simultáneos:** ¿puede un load en EX generar stall por culpa del
HALT en ID? No, por dos razones: (1) el HALT que genera el assembler es `0x00000073`, cuyo
campo rs1 (bits [19:15]) vale 0, y la hazard unit exige `id_ex_rd != 0` → nunca hay match
en rs1; (2) el opcode 1110011 no está en la lista de `uses_rs1` ni de `uses_rs2`, así que
aunque el encoding cambiara, tampoco se comparan sus campos. **Nunca hay stall por HALT.**

---

## 16. TIMING DEL PIPELINE — EJEMPLO CICLO A CICLO (VERIFICADO)

Vamos a seguir `sim/programa_tb.asm` ciclo por ciclo. Esta tabla NO está hecha a
mano: sale de correr `python pipeline_sim.py programa_tb.asm --trace`, o sea que
está verificada contra el golden model (que replica el Verilog). El programa:

```
00: addi x1, x0, 5        10: lw   x4, 0(x0)
04: addi x2, x0, 10       14: add  x5, x4, x1    <- LOAD-USE: usa x4 del lw
08: add  x3, x1, x2       18: beq  x3, x5, salto <- 15 != 20: NO se toma
0C: sw   x3, 0(x0)        1C: addi x6, x0, 1
                          20: addi x7, x0, 7     (salto: apunta aca)
                          24: halt
```

**Qué instrucción está en cada etapa en cada ciclo** (las direcciones son el PC
de cada instrucción; `-` = burbuja/NOP):

| Ciclo | IF | ID | EX | MEM | WB | Comentario |
|-------|----|----|----|-----|----|------------|
| 0  | 00 | -  | -  | -   | -  | arranque, pipeline vacío |
| 1  | 04 | 00 | -  | -   | -  | |
| 2  | 08 | 04 | 00 | -   | -  | |
| 3  | 0C | 08 | 04 | 00  | -  | |
| 4  | 10 | 0C | 08 | 04  | 00 | x1=5 se escribe al final de este ciclo |
| 5  | 14 | 10 | 0C | 08  | 04 | |
| 6  | 18 | 14 | 10 | 0C  | 08 | **lw en EX, `add x5` en ID → load-use** |
| 7  | 18 | 14 | -  | 10  | 0C | **STALL**: PC y IF/ID congelados, burbuja en EX |
| 8  | 1C | 18 | 14 | -   | 10 | `add x5` entra a EX; x4 llega por forwarding MEM/WB→EX |
| 9  | 20 | 1C | 18 | 14  | -  | beq en EX: 15−20=−5 ≠ 0 → NO salta |
| 10 | 24 | 20 | 1C | 18  | 14 | x5=20 se escribe |
| 11 | 28* | 24 | 20 | 1C | 18 | **halt en ID**: PC se congela, IF/ID←NOP al final |
| 12 | 28* | -  | 24 | 20  | 1C | halt viaja a EX; x6=1 se escribe |
| 13 | 2C* | 28* | - | 24  | 20 | PC vuelve a avanzar (ver 18); x7=7 se escribe |
| 14 | 30* | 2C* | 28* | -  | 24 | **halt llega a WB → halt_done=1** (14 ciclos) |

`*` = direcciones DESPUÉS del halt: la memoria ahí vale 0 (o basura de un
programa anterior), que decodifica como NOP (opcode desconocido → control en 0,
ver sección 7). Entran al pipeline pero son inertes: no escriben registros ni
memoria. La explicación completa de por qué el PC avanza después del halt está
en la sección 18.

Los 3 momentos clave, en detalle:

### 16.1. Forwarding doble en el ciclo 4/5 (el caso que más confunde)

`add x3, x1, x2` (en 08) tiene DOS dependencias a la vez: x1 la produce
`addi x1` (2 instrucciones atrás) y x2 la produce `addi x2` (1 instrucción
atrás). Cuando el `add` está en EX (ciclo 4... entra a ID/EX al final del ciclo
4 y se ejecuta en el 5 — la tabla muestra la posición en el latch):

- `addi x2` está en MEM → su resultado (10) está en el latch **EX/MEM** →
  `forward_b = 10` → alu_b = 10 (distancia 1: cortocircuito EX/MEM→EX).
- `addi x1` está en WB → su dato (5) está en **MEM/WB** → `forward_a = 01` →
  alu_a = 5 (distancia 2: cortocircuito MEM/WB→EX).
- Resultado: 5 + 10 = 15 ✓, sin ningún stall.

Ojo con la intuición: en el ciclo 4 el `add` está en ID y `addi x2` está en EX
*en el mismo ciclo*. El resultado de `addi x2` todavía no existe registrado —
pero no hace falta: al ciclo siguiente el `add` ya está en EX y `addi x2` ya
pasó a MEM, y el forwarding lo toma de EX/MEM. **El forwarding nunca mira la
etapa EX del ciclo actual, mira los latches EX/MEM y MEM/WB** (resultados ya
computados de instrucciones más viejas).

### 16.2. Load-use stall (ciclos 6–8)

```
ciclo 6:  lw x4 en EX (mem_read=1, rd=x4);  add x5,x4,x1 en ID (rs1=x4)
          hazard_unit: mem_read && rd==rs1 → stall=1
          → pc_enable=0 (PC no avanza), if_id_enable=0 (IF/ID retiene el add),
            id_ex_flush=1 (burbuja entra a EX en el ciclo 7)
ciclo 7:  lw pasa a MEM y lee mem[0]=15; el add sigue clavado en ID
ciclo 8:  el add por fin entra a EX. El lw está en WB: su dato (15) viaja por
          MEM/WB → forward_a=01 → alu_a=15. alu_b=x1=5 (regfile) → 20 ✓
```

El stall de UN ciclo basta porque el dato del load existe al final de MEM, y un
ciclo después ya está en el latch MEM/WB, que es una de las fuentes del
forwarding. Es exactamente el esquema de Patterson & Hennessy (figura 4.53 del
libro).

### 16.3. Branch NO tomado (ciclo 9)

El `beq x3, x5` hace SUB en la ALU: 15 − 20 = −5 → `zero=0` → `take_branch=0`
→ `pc_src=0` → nadie flushea nada y `addi x6` (que ya venía atrás) sigue su
camino. Si hubiera saltado, `pc_src=1` mataba a `addi x6` y a `addi x7` (las 2
instrucciones que entraron después del beq) y el PC cargaba `salto` (0x20).

### 16.4. Cuentas finales

- Ciclos = N + 3 (llenado) + 1 (stall) = 10 + 3 + 1 = **14 ciclos** (la fórmula está
  deducida en 2B.2). CPI = 14/10 = **1.4**. El único ciclo "perdido" del programa es
  el load-use; el llenado es el costo fijo de arrancar el pipeline.

---

## 16-BIS. BIOGRAFÍA DE UNA INSTRUCCIÓN (`lw x4, 0(x0)`, señal por señal)

Para cerrar el timing, sigamos UNA instrucción de `programa_tb` por las 5 etapas
con los valores exactos de cada señal (todo verificado contra el trace). El lw está
en la dirección 0x10 y su encoding es `0x00002203`.

**Ciclo 4 — IF:** el PC vale 0x10 → `imem.mem[0x10[9:2]] = mem[4]` devuelve
`0x00002203` asincrónicamente. `pc_plus4 = 0x14`. Al final del ciclo, el latch IF/ID
guarda `{pc=0x10, pc+4=0x14, instr=0x00002203}`.

**Ciclo 5 — ID:** se corta la instrucción en campos: `opcode=0000011` (load),
`rs1=instr[19:15]=0` (x0), `rd=instr[11:7]=4`, `funct3=010` (lw), `imm=sext(instr[31:20])=0`.
La Control Unit emite: `alu_op=000 (ADD)`, `alu_src=1`, `mem_read=1`, `reg_write=1`,
`mem_to_reg=01`. El regfile lee x0 → 0. La hazard unit mira la etapa EX (ocupada por
el `sw`, `mem_read=0`) → **no hay stall**. Al final del ciclo, ID/EX carga todo esto.

**Ciclo 6 — EX:** la forwarding unit compara `rs1=0` contra EX/MEM.rd=3 y MEM/WB.rd=2
→ sin match → `forward_a=00` → `alu_a = 0` (del latch). `alu_src=1` → `alu_b = imm = 0`.
`alu_ctrl = ADD` → `alu_result = 0 + 0 = 0` ← **esa es la dirección de memoria**.
Ojo: en este mismo ciclo la hazard unit detecta que el `add x5,x4,x1` de ID usa el
`rd=4` de este lw → genera el stall (el lw no espera a nadie; es el *consumidor* el
que espera al lw). Al final del ciclo, EX/MEM guarda `{alu_result=0, rd=4, mem_read=1,
funct3=010, reg_write=1, mem_to_reg=01}`.

**Ciclo 7 — MEM:** `dmem` lee en la dirección 0 con `funct3=010` (lw):
`rdata = {mem[3],mem[2],mem[1],mem[0]} = 32'd15` (el `sw` lo había escrito al final
del ciclo 6 — justo a tiempo). Al final del ciclo, MEM/WB guarda `{mem_data=15,
alu_result=0, rd=4, reg_write=1, mem_to_reg=01}`.

**Ciclo 8 — WB:** el mux de WB elige por `mem_to_reg=01` el dato de memoria:
`wb_write_data = 15`. Como `reg_write=1` y `rd=4 ≠ 0`, al final del ciclo el banco
escribe **x4 ← 15**. Y en paralelo, el `add x5` que está en EX en este mismo ciclo
toma el 15 por forwarding MEM/WB→EX (`forward_a=01`) — **ni siquiera esperó a la
escritura**.

Moraleja: la instrucción tardó 5 ciclos en atravesar el pipeline (latencia), pero en
cada uno de esos ciclos OTRAS 4 instrucciones avanzaron junto con ella (throughput).
Eso es literalmente todo lo que hace el procesador, repetido 14 veces para este
programa.

---

## 17. RIESGOS: RESUMEN DE TODOS LOS CASOS

### 17.1. Distancia 1 (EX/MEM → EX forwarding)
```
add x1, x2, x3
sub x4, x1, x5    <-- usa x1 recién producido
```
Forwarding unit: EX/MEM.rd(x1) == ID/EX.rs1(x1) → forward_a=10.
**Sin stall.**

### 17.2. Distancia 2 (MEM/WB → EX forwarding)
```
add x1, x2, x3
nop               <-- o cualquier instrucción que no usa x1
sub x4, x1, x5
```
Forwarding unit: MEM/WB.rd(x1) == ID/EX.rs1(x1) → forward_a=01.
**Sin stall.**

### 17.3. Load-use (stall de 1 ciclo + MEM/WB → EX forwarding)
```
lw x1, 0(x2)
add x3, x1, x4    <-- usa x1: STALL 1 ciclo
```
Hazard unit detecta: ID/EX.mem_read=1, ID/EX.rd=x1, IF/ID.rs1=x1 → stall.
Después del stall, el load está en WB y el forwarding MEM/WB → EX entrega el dato.
**1 stall.**

### 17.4. Control hazard (branch tomado)
```
beq x1, x2, target
instr1            <-- flusheada
instr2            <-- flusheada
target: instr3    <-- se ejecuta
```
El branch se resuelve en EX. Las dos instrucciones después del branch (en ID y en IF)
se matan: IF/ID ← NOP, ID/EX ← burbuja. PC ← target.
**2 ciclos de penalidad.**

### 17.5. Load-store (MEM/WB → MEM forwarding, SIN stall)
```
lw x1, 0(x2)
sw x1, 4(x3)      <-- guarda x1 (el dato del load)
```
El dato del store no se necesita en EX (solo la dirección), así que la hazard unit NO
frena. En EX del sw, forward_b = EX/MEM → lw solo tiene la dirección calculada, no el
dato → el valor que viaja en EX/MEM.rs2_data es EQUIVOCADO, pero no importa: en MEM del
sw, el lw ya está en WB y `store_fwd` detecta `wb_rd(x1) == ex_mem_rs2(x1)` →
`store_data = wb_write_data` = el dato cargado por el lw. **Forwarding en dos tiempos:
EX no resuelve, MEM corrige. Cero stalls.** (Verificado: test_memoria, mem[12] =
0x12345678, sin stall.)

---

## 18. HALT — CÓMO SE VACÍA EL PIPELINE AL TERMINAR (COMPORTAMIENTO REAL)

Esta sección describe lo que hace **realmente** el hardware (verificado contra
`pipeline_sim.py --trace` y contra la FSM de la debug unit), porque hay dos
detalles finos que una explicación "de libro" se pierde.

### 18.1. La secuencia exacta

Supongamos HALT en la dirección `H`, con instrucciones reales todavía en
vuelo (`i1..i4`, anteriores al halt):

```
ciclo N:   ID=halt, EX=i1, MEM=i2, WB=i3        <- halt_in_id = 1
             → pc_enable = 0: el PC NO avanza este ciclo
             → IF/ID ← NOP (flush): la instrucción de H+4 NO entra este ciclo
             → ID/EX ← halt (con todo el control en 0: no escribe nada)
ciclo N+1: EX=halt, MEM=i1, WB=i2
             → halt ya no está en ID → halt_in_id = 0 → el PC VUELVE A AVANZAR
             → IF/ID ← mem[H+4]   (¡se busca la palabra siguiente al halt!)
ciclo N+2: MEM=halt, WB=i1, EX←mem[H+4]... 
ciclo N+3: WB=halt  → halt_done = 1
```

### 18.2. Detalle fino 1: el PC avanza después del halt (y está bien)

Cuando el halt está en ID, el PC se congela UN ciclo (para no perder el punto
de parada) y IF/ID se carga un NOP. Pero en cuanto el halt sale de ID,
`halt_in_id` baja y `pc_enable = clock_enable && !stall && 1 = 1`: **el PC
sigue avanzando y se buscan las palabras de H+4, H+8, H+12...**

¿Por qué no pasa nada? Porque lo que entra detrás del halt es **inerte por
construcción**:

- Si la memoria después del programa está en 0 (recién cargada), el opcode
  `0000000` no es conocido → la Control Unit saca todo en 0 → es un NOP
  (sección 7). No escribe registros, no toca memoria, no salta.
- Si quedó basura de un programa anterior que decodifica como algo "real"
  (un store, un add...), tampoco tiene efecto: cuando el halt llega a WB la
  Debug Unit corta `clock_enable`, y **toda escritura del datapath está
  gateada con clock_enable** (la dmem con `mem_write && clock_enable`, el
  banco con `wb_reg_write && clock_enable`). Con el clock_enable en 0, nada
  de lo que quedó en vuelo puede escribir.

Es decir: el "vaciado" que pide la consigna no se logra impidiendo que entre
nada más, sino garantizando que **todo lo que sigue al HALT es incapaz de
modificar el estado arquitectónico**. El resultado visible (registros y
memoria) es EXACTAMENTE el mismo que si el pipeline se hubiera drenado por
completo.

### 18.3. Detalle fino 2: halt_done dura 1 ciclo y la FSM reacciona 1 ciclo después

`halt_done = mem_wb_halt` es combinacional. Cuando el halt llega a WB
(ciclo N+3), la FSM está en ST_RUN_CONT y lo ve **en ese mismo ciclo**, pero
recién baja `clock_enable` para el ciclo siguiente. Consecuencia: hay **un
flanco más** con el clock habilitado, en el que:

- MEM/WB ← lo que había en EX/MEM (una palabra post-halt, inerte) →
  `halt_done` vuelve a 0. Por eso halt_done es un pulso de 1 ciclo, no un
  nivel permanente.
- Todo el pipeline avanza un paso más y el PC hace un fetch extra.

**Consecuencia observable en el dump (modo continuo):** el estado queda 1
ciclo "adelantado" respecto al golden model:

| Cosa | Golden model (al detectar halt) | Dump real de la FPGA |
|------|--------------------------------|----------------------|
| Registros x0..x31 | ✓ | **idénticos** ✓ |
| Memoria de datos  | ✓ | **idéntica** ✓ |
| PC | `H + 12` | `H + 16` (un fetch extra) |
| Latch MEM/WB | `halt=1` | la palabra inerte que venía detrás |
| IF/ID, ID/EX | NOPs | palabras post-halt (inertes) |

Ejemplo con `programa_tb` (halt en 0x24): el modelo dice PC=0x30 al terminar;
en la FPGA el dump muestra PC=0x34. **No es un bug**: es el ciclo de reacción
de la FSM. Lo importante — registros y memoria — coincide al 100%.

### 18.4. Qué pasa al hacer step DESPUÉS del halt

En modo paso a paso no hay FSM que frene automáticamente: cada `S` da un ciclo
de clock, siempre. Si seguís haciendo step después de que el halt llegó a WB,
las palabras post-halt empiezan a ejecutarse de verdad (ahora sí hay
clock_enable). Con memoria en 0 son NOPs inofensivos que solo hacen avanzar el
PC; con basura vieja pueden escribir registros/memoria. Es el comportamiento
esperado y la respuesta a la pregunta (e) de la consigna (sección 31).

### 18.5. Y si querés correr el programa OTRA VEZ

Después de un `run` que llegó al halt, el PC quedó en `H+16` y los latches
tienen palabras post-halt. Si mandás `C` de nuevo **sin resetear**, la
ejecución continúa desde ahí (a lo sumo re-ejecuta el programa cuando el PC
dé la vuelta por el wrap de la imem, pero con registros y memoria sucios).
**Para re-correr limpio: `reset` (o `load`) y después `run`.** El comando
`load` ya resetea solo, por eso el flujo load → run siempre es limpio.

---

## 19. DEBUG UNIT (debug_unit.v) — FSM de control

Es una máquina de estados finitos que recibe comandos por UART y controla el procesador.

**Estados:**

| Estado | Qué hace |
|--------|---------|
| IDLE | Espera un comando por UART (rx_done). clock_enable = 0. |
| LOAD_N | Recibe 4 bytes (LSB primero) que forman N: cantidad de instrucciones a cargar. |
| LOAD_DATA | Recibe N×4 bytes, los va ensamblando en palabras de 32 bits y las escribe en la imem (imem_we=1). Al terminar, va a RESET. |
| RUN_CONT | clock_enable = 1 continuo. Si halt_done → va a DUMP_LATCH. |
| STEP | clock_enable = 1 un solo ciclo (entró con enable=1, al salir lo baja). Va a DUMP_LATCH. |
| DUMP_LATCH | Captura debug_data (el mux ya devuelve el valor según debug_addr). |
| DUMP_SEND | tx_start = 1 con el byte LSB de la palabra actual. |
| DUMP_WAIT | Espera tx_done. Si terminó la palabra (4 bytes), avanza a la siguiente o vuelve a IDLE si ya mandó las 78. |
| RESET | proc_reset = 1 un ciclo, vuelve a IDLE. |

**Comandos (1 byte):**

| Byte | Comando | Descripción |
|------|---------|-------------|
| 'L' (0x4C) | Load | Carga programa (recibe N + N×4 bytes) |
| 'C' (0x43) | Continuous | Corre hasta HALT |
| 'S' (0x53) | Step | Un ciclo de clock |
| 'D' (0x44) | Dump | Vuelca estado sin ejecutar |
| 'R' (0x52) | Reset | Resetea procesador (PC=0, latches NOP) |

**Pulso de clock_enable para STEP:**
La FSM entra a ST_STEP con `clock_enable = 1` (se lo puso ST_IDLE al recibir 'S').
Durante ese ciclo, el datapath avanza UN flanco. Al ciclo siguiente, la FSM está en
ST_STEP y baja `clock_enable = 0`. Resultado: exactamente un ciclo de avance.

**Pulso para RUN_CONT:**
ST_RUN_CONT mantiene `clock_enable = 1`. Si halt_done se activa, baja `clock_enable = 0`
y va a DUMP. Al bajar enable, el datapath ya NO avanza más.

**IMPORTANTE: timing de halt_done.** La señal halt_done se activa en el mismo ciclo que
MEM/WB carga el halt (o sea, al final del ciclo donde WB recibió halt). La FSM en
ST_RUN_CONT lo ve en el ciclo siguiente y corta. El datapath ya no avanza. Pipeline vacío.
El dump lee valores estables.

---

## 20. PROTOCOLO UART COMPLETO

### 20.1. PC → FPGA (comandos y carga)

**Load (L):**
```
Byte 0: 'L' (0x4C)
Bytes 1-4: N (32-bit, LSB first) = cantidad de instrucciones
Bytes 5...: N×4 bytes con las instrucciones (cada una 32-bit, LSB first)
```

Ejemplo con N=2, instrucciones 0x12345678 y 0x9ABCDEF0:
```
4C  02 00 00 00  78 56 34 12  F0 DE BC 9A
L   N=2          instr 0       instr 1
```

Al terminar, la Debug Unit resetea automáticamente el procesador.

**Run (C), Step (S), Dump (D), Reset (R):** un solo byte.

### 20.2. FPGA → PC (dump)

Después de C, S o D, la FPGA envía 78 palabras de 32 bits, cada una LSB first:

```
Palabras 0..31:  x0..x31 (registros)
Palabras 32..63: memoria de datos (primeras 32 palabras, byte addr 0..127)
Palabras 64..77: PC y latches del pipeline
```

Total: 78 × 4 = 312 bytes.

La interface.py lee exactamente 312 bytes con timeout de 30 segundos y los interpreta.

### 20.3. Walkthrough completo: `load fibonacci.asm` + `run`, byte por byte

Esto es EXACTAMENTE lo que viaja por el cable (verificado contra el assembler):

**PC → FPGA (61 bytes):**
```
4C                'L' = comando Load
0E 00 00 00       N = 14 instrucciones (32 bits, LSB primero)
93 02 00 00       instr 0: addi x5, x0, 0   = 0x00000293
13 03 10 00       instr 1: addi x6, x0, 1   = 0x00100313
... (12 palabras más) ...
73 00 00 00       instr 13: halt            = 0x00000073
```

**Dentro de la FPGA:**
1. ST_IDLE recibe `4C` → ST_LOAD_N.
2. ST_LOAD_N junta los 4 bytes de N (shift right, el primero recibido queda en el
   byte bajo): `instr_count = 14`.
3. ST_LOAD_DATA junta de a 4 bytes por palabra (`{rx_data, load_shift}`) y pulsa
   `imem_we` con `imem_waddr = 0, 1, 2, ... 13`. Cada palabra se escribe en la imem
   en el flanco siguiente.
4. Al completar la última → ST_RESET: `proc_reset = 1` un ciclo (PC=0, latches NOP)
   → ST_IDLE. La carga tardó ~32 ms por UART; la escritura en imem fue instantánea
   en comparación (1 palabra por ciclo de clock, pero llega 1 byte cada ~0.5 ms).

**PC → FPGA:** `43` ('C' = continuo).

**Dentro de la FPGA:** ST_RUN_CONT pone `clock_enable = 1` → el procesador corre
fibonacci en ~98 ciclos (≈2 µs @50 MHz) → `halt_done` pulsa → la FSM baja
`clock_enable` y arranca el dump: para cada una de las 78 palabras, captura
`debug_data` (ST_DUMP_LATCH) y manda sus 4 bytes LSB primero (ST_DUMP_SEND/WAIT,
esperando `tx_done` entre bytes).

**FPGA → PC (312 bytes):**
```
00 00 00 00   palabra 0:  x0  = 0
37 00 00 00   palabra 5:  x5  = 55   (fib(10))
59 00 00 00   palabra 6:  x6  = 89   (fib(11))
...
22 00 00 00   palabra 41: mem[36] = 34  (palabra de dump 32+9)
40 00 00 00   palabra 64: PC = 0x44  (halt en 0x34 + 0x10, ver 18.3)
... (latches con palabras post-halt inertes)
```

**En la PC:** `interface.py` junta los 312 bytes, los parte en 78 enteros
little-endian y los imprime formateados (registros en 4 columnas, memoria, latches).

---

---

## 21. BAUD RATE GENERATOR + UART RX + UART TX (REUSO DEL TP2)

Estos tres módulos vienen directo de `trabajoPractico2` sin modificaciones. Están probados
y andan. Si tu TP2 funcionó, esto también.

**baud_rate_generator:** genera un tick a `BAUD_RATE × 16` Hz para el sobremuestreo.
Con CLOCK_FREQ=50000000 y BAUD_RATE=19200 → `DIVISOR = 50e6/307200 − 1 = 161` (la
división entera trunca): el contador cuenta 162 clocks por tick → baud real 19290,
error +0.47% (cuenta completa en 2B.5). Si tu placa es Basys3 con clock de 100 MHz,
ajustá CLOCK_FREQ a 100_000_000 (o usá un Clock Wizard de Vivado para generar 50 MHz).

**uart_rx:** FSM que muestrea el pin RX, sincroniza con el start bit, lee 8 bits de datos
y el stop bit. Cuando termina, pulsa `rx_done_tick` un ciclo.

**uart_tx:** FSM que recibe `tx_start` + `d_in[7:0]`, serializa y transmite con start bit,
8 data bits y stop bit. Cuando termina, pulsa `tx_done_tick`.

La interfaz entre la Debug Unit y los módulos UART es exactamente la misma que en tu TP2
(`int_uart_alu.v`): la Debug Unit espera `rx_done`, lee `rx_data`, y para transmitir pone
`tx_data` + `tx_start=1` y espera `tx_done`.

---

## 22. TOP.V — INTEGRACIÓN FINAL

```verilog
module top (clk, reset, uart_rx_pin, uart_tx_pin, leds);
```

Conecta:
```
baud_rate_generator → s_tick → uart_rx, uart_tx
uart_rx → rx_data, rx_done → debug_unit
debug_unit → tx_data, tx_start → uart_tx
debug_unit → proc_reset, clock_enable → processor
debug_unit → imem_we, imem_waddr, imem_wdata → processor
debug_unit → debug_addr → processor → debug_data → debug_unit
processor → halt_done → debug_unit
```

El reset del sistema (botón) va a los módulos UART y a la Debug Unit. El procesador recibe
`reset || proc_reset` (se resetea tanto con el botón como cuando la Debug Unit lo ordena).

Los LEDs opcionales muestran `halt_done` y `clock_enable` (sirve para saber si está corriendo
o frenado sin necesidad de la PC).

---

## 23. CONSTRAINTS PARA BASYS 3 (constraints_basys3.xdc)

Archivo de ejemplo. Los pines hay que verificarlos contra el master XDC de Digilent. El
reloj en Basys 3 es de 100 MHz (W5). Si tu `baud_rate_generator` usa 50 MHz, tenés dos
opciones:
1. Poner `CLOCK_FREQ = 100_000_000` en el top.
2. Usar el Clock Wizard de Vivado para generar un clock de 50 MHz desde los 100 MHz.

**IMPORTANTE:** Si usás Clock Wizard, el reset del procesador tiene que esperar a que el
MMCM/PLL se estabilice (la señal `locked` del Clock Wizard).

---

## 24. PYTHON: ASSEMBLER (assembler.py)

Traduce ensamblador RISC-V a código máquina. **Dos pasadas:**
1. Recolecta etiquetas y direcciones.
2. Ensambla cada instrucción resolviendo referencias a etiquetas.

**Soporta:**
- Todos los formatos: R, I, S, B, U, J
- Loads/stores con sintaxis `lw x1, 8(x2)`
- Pseudo-instrucciones: `nop`, `li`, `mv`, `j`, `ret`, `halt`
- `li` se expande a `lui` + `addi` si el inmediato no entra en 12 bits
- Nombres ABI de registros: `zero, ra, sp, gp, tp, t0-t6, s0-s11, a0-a7`
- Comentarios con `#` o `;`
- Etiquetas terminadas en `:`

**Uso:**
```
python assembler.py programa.asm                  # genera programa.hex
python assembler.py programa.asm -o salida.hex    # nombre custom
python assembler.py programa.asm --print          # muestra todo
```

**Formato de salida:** una palabra de 32 bits por línea en hex (8 dígitos), sin `0x`.
Listo para `$readmemh` en simulación.

---

## 25. PYTHON: INTERFACE (interface.py) — CLI

Interfaz por línea de comandos que habla con la Debug Unit por UART (usando `pyserial`).

**Menú de comandos:**
```
debug> load fibonacci.asm      # ensambla y carga por UART
debug> run                     # corre hasta HALT, muestra todo
debug> step 5                  # 5 pasos, mostrando cada uno
debug> dump                    # muestra estado sin ejecutar
debug> reset                   # resetea el procesador
debug> regs                    # solo registros (del último dump)
debug> mem 20                  # primeras 20 palabras de memoria
debug> quit                    # salir
```

**Flujo de un `load`:**
1. Ensambla el `.asm` con `assembler.assemble()` → lista de enteros de 32 bits.
2. Arma el payload: `b'L' + N.to_bytes(4,'little') + bytes de cada instrucción`.
3. Manda todo por serial.
4. Espera 50 ms (la FSM resetea el procesador al terminar).

**Flujo de un `run`:**
1. Manda `b'C'`.
2. Espera 312 bytes con timeout de 30s.
3. Interpreta y muestra registros, memoria y latches.

**Mostrar registros:** en 4 columnas, con nombre ABI y valor en hex + signed decimal.
**Mostrar memoria:** palabra por palabra, hex + decimal con signo.
**Mostrar latches:** con nombres descriptivos.

---

## 26. PYTHON: GOLDEN MODEL (pipeline_sim.py) — Simulador del Pipeline

Réplica EXACTA de la semántica del `processor.v` en Python. ¿Para qué sirve?

**Antes de bajar a la FPGA:**
```
python pipeline_sim.py fibonacci.asm --trace
```
Te muestra ciclo a ciclo qué pasa en el pipeline y los valores finales de registros y
memoria. Si el programa no anda acá, en la FPGA tampoco.

**Para debuggear diferencias:**
1. Corrés el programa en la FPGA (con step).
2. Recibís el dump en cada ciclo.
3. Comparás registro por registro y latch por latch con lo que dice `pipeline_sim.py` en el
   mismo ciclo.

Si difieren, el bug está en el hardware (probablemente un cableado mal, un control mal
decodificado, o un timing de enable/flush incorrecto).

**El modelo implementa:**
- Misma ALU, mismos códigos de control.
- Forwarding con idéntica prioridad.
- Stall de 1 ciclo por load-use (sin stall para el dato de stores, 4.4).
- Flush de 2 etapas en saltos tomados.
- Drenado del pipeline con HALT.
- Bypass WB → ID en el regfile.
- Forwarding MEM/WB → MEM para store data.

### 26.1. Por qué esta metodología (es la que usa la industria)

Verificar un diseño con un **modelo de referencia (golden model)** es la práctica
estándar en verificación de hardware: se escribe un modelo de alto nivel (acá,
Python) que replica la semántica ciclo a ciclo del RTL, y se comparan las salidas.
La jerarquía de verificación de este TP, de más barata a más cara:

| Nivel | Herramienta | Qué atrapa | Costo de correr |
|-------|-------------|------------|-----------------|
| 1. Golden model | `pipeline_sim.py` | Bugs de lógica/semántica, programas mal escritos | milisegundos |
| 2. Testbench RTL | `tb_alu.v`, `tb_processor.v` en Vivado | Bugs de RTL vs. modelo (cableados, enables, timing de flancos) | segundos |
| 3. FPGA real | `interface.py` + diff contra niveles 1-2 | Bugs de síntesis, constraints, UART, baud rate | minutos |

La regla de oro: **ningún bug debería llegar al nivel 3**. Si el nivel 1 y el 2
coinciden y el 3 difiere, el bug está en la interfaz con el mundo real (baud rate,
pines, reset), no en el pipeline. Por eso el checklist (sección 38) exige pasar los
niveles 1 y 2 antes de sintetizar.

---

## 27. PROGRAMAS DE PRUEBA

Todos ubicados en `TP_Final/programs/`. Cada uno cubre un conjunto de features:

### 27.1. programa_tb.asm (para el testbench)
10 instrucciones, 14 ciclos. Prueba: ALU, forwarding (EX/MEM y MEM/WB), store, load,
load-use stall, branch NO tomado, HALT.
**Resultado esperado:** x1=5, x2=10, x3=15, x4=15, x5=20, x6=1, x7=7, mem[0]=15.

### 27.2. test_aritmetica.asm
16 instrucciones, 19 ciclos. Prueba: todas las operaciones R-type e I-type, shifts,
SLT/SLTU, inmediatos negativos, SRA aritmético.
**Resultado esperado:** x1=10, x2=20, x3=30, x4=-10, x5=0, x6=30, x7=30, x8=30720,
x9=0, x10=-8, x11=-1, x12=1, x13=0, x14=100, x15=50.

### 27.3. test_memoria.asm
18 instrucciones, 21 ciclos. Prueba: sw, sh, sb, lw, lh, lb, lhu, lbu, lw→sw pegados
(forwarding MEM→MEM SIN stall, sección 17.5), distintos anchos y extensión de signo.

### 27.4. test_saltos.asm
14 instrucciones, 44 ciclos. Prueba: bne (loop), beq, jalr (ret), jal (llamada a
subrutina), pseudo-instrucción `j` (jal x0). Verifica que `jalr x0, 0(x1)` vuelve
correctamente después del `jal`.
**Resultado esperado:** x1=0x24 (dirección de retorno), x5=5, x6=15, x10=42, x11=111.

### 27.5. fibonacci.asm
14 instrucciones + loop de 10 iteraciones, 98 ciclos. Calcula Fibonacci(0..9) en memoria:
0, 1, 1, 2, 3, 5, 8, 13, 21, 34. Prueba todo integrado: ALU, stores, branches, loop,
forwarding (loop cerrado con dependencias RAW).
**Resultado esperado:** mem[0..36] = 0,1,1,2,3,5,8,13,21,34; x11=34.

**Todos fueron verificados con `pipeline_sim.py` y dan los resultados esperados.**

### 27.6. Cómo leer el dump real: dos ejemplos completos

**Ejemplo 1 — fibonacci, palabras de memoria del dump.** Después de `run`, las
palabras 32..63 del dump son la memoria de datos en palabras de 4 bytes:

| Palabra dump | Dir. byte | Valor | Es |
|--------------|-----------|-------|-----|
| 32 | 0  | 0  | fib(0) |
| 33 | 4  | 1  | fib(1) |
| 34 | 8  | 1  | fib(2) |
| 35 | 12 | 2  | fib(3) |
| 36 | 16 | 3  | fib(4) |
| 37 | 20 | 5  | fib(5) |
| 38 | 24 | 8  | fib(6) |
| 39 | 28 | 13 | fib(7) |
| 40 | 32 | 21 | fib(8) |
| 41 | 36 | 34 | fib(9) → también quedó en x11 por el `lw x11, 36(x0)` final |

**Ejemplo 2 — test_memoria, mapa BYTE a BYTE (little-endian en acción).** Después
del `sw 0x12345678` en [0], `sh 0xBCDE` en [4] y `sb 0x5A` en [8], los primeros 16
bytes de la dmem quedan:

```
dir:   0    1    2    3    4    5    6    7    8    9   10   11   12   13   14   15
byte: 78   56   34   12   DE   BC   00   00   5A   00   00   00   78   56   34   12
       └─ sw: 0x12345678 ┘   └ sh: 0xBCDE ┘         └sb┘         └─ lw;sw copia ─┘
```

De ese mapa se deducen TODAS las lecturas del programa (y se entiende por qué):
- `lw 0(x0)`  = bytes 78 56 34 12 → `0x12345678` ✓
- `lh 0(x0)`  = bytes 78 56 → `0x5678` (bit15=0, signo +) ✓
- `lb 1(x0)`  = byte 56 → `0x56` ✓
- `lh 4(x0)`  = bytes DE BC → `0xBCDE`, bit15=1 → extensión de signo → `0xFFFFBCDE` ✓
- `lhu 4(x0)` = mismos bytes, extensión de cero → `0x0000BCDE` ✓

Si podés predecir el dump byte a byte antes de correrlo, entendiste la memoria.

---

## 28. TESTBENCHES

### 28.1. tb_alu.v
Prueba todas las operaciones de la ALU con entradas fijas y verifica resultados + flag zero.
Rápido, sirve para asegurarse de que la ALU no tiene bugs tontos.

### 28.2. tb_processor.v
**El testbench más importante.** Carga `program.hex` en la imem y corre el procesador
completo con `clock_enable = 1`. Espera `halt_done` y verifica que los registros y la
memoria tengan los valores esperados.

```
$readmemh("program.hex", dut.imem.mem);   // carga el programa
...
while (!halt_done && timeout < 1000) @(posedge clk);   // corre
...
if (dut.regfile.regs[5] !== 20) begin   // verifica x5=20
...
```

**CORRÉ ESTO ANTES DE SINTETIZAR.** Si el testbench pasa, el diseño es correcto en
simulación funcional. Si no pasa, hay un bug y no vale la pena perder tiempo con la FPGA.

Para correrlo en Vivado:
1. Agregá `program.hex`, `programa_tb.asm` y todos los `.v` al proyecto de simulación.
2. Poné `tb_processor` como top de simulación.
3. Corré behavioral simulation.
4. Si pasan todas las verificaciones (0 errores), el procesador funciona.

---

## 29. CÓMO SIMULAR EN VIVADO

1. Creá un nuevo proyecto (o usá el mismo para sim y synth).
2. Agregá como fuentes de simulación todos los `.v` de `verilog/` y `sim/`.
3. Agregá `program.hex` (lo generás con `assembler.py` corriendo sobre `sim/programa_tb.asm`).
4. Seteá `tb_processor` como top de simulación.
5. Hacé "Run Behavioral Simulation".
6. Mirá la consola de Tcl: debería decir "PROCESADOR: TODAS LAS PRUEBAS PASARON".
7. Si hay errores, mirá las formas de onda (agg al wave window: dut.pc, dut.regfile.regs[1],
   dut.regfile.regs[5], dut.halt_done, dut.clock_enable, etc.).

---

## 30. CÓMO SINTETIZAR Y BAJAR A LA FPGA

1. Creá un proyecto de Vivado para implementación.
2. Agregá como fuentes de diseño todos los `.v` de `verilog/`.
3. Seteá `top` como top module.
4. Agregá el archivo de constraints `.xdc` (verificá los pines contra tu placa).
5. Corré Synthesis → Implementation → Generate Bitstream.
6. Conectá la placa por USB y programala.
7. Abrí `interface.py`:
   ```
   python interface.py COM5
   ```
   (el puerto lo ves en Device Manager o con el comando `ports` dentro de la interfaz).

8. Cargá un programa:
   ```
   debug> load ../programs/fibonacci.asm
   ```
9. Ejecutá:
   ```
   debug> run
   ```
10. Verificá que los resultados coincidan con los del golden model.

---

## 31. PREGUNTAS DE LA CONSIGNA RESPONDIDAS

### a. ¿Es necesario vaciar la memoria?
**No**, al menos no automáticamente. Cada programa nuevo se carga desde la dirección 0 y HALT
detiene la ejecución antes de leer basura. Si un programa usa menos direcciones de datos que
el anterior, puede encontrar datos viejos, pero eso es responsabilidad del programador
inicializar sus variables. La interfaz podría tener un comando "clear memory" (no implementado
por simplicidad, pero trivial de agregar: mandar N bytes en 0 por UART).

### b. ¿Y los registros?
**No es necesario.** El banco de registros se resetea con el reset del procesador, y un
programa bien escrito inicializa los registros que usa (x0 es siempre 0). Si querés limpiar
todo, un comando de reset lo hace (proc_reset borra PC y latches). Para borrar los 32
registros haría falta un reset del regfile o escribir 0 en cada uno (no implementado, pero
se puede agregar en la Debug Unit como un lazo que escribe 0 en x1..x31 por el puerto de
debug... o simplemente confiar en que el programa inicializa lo que usa).

### c. ¿Se necesita vaciar el pipeline?
**SÍ**, y se hace de dos formas:
- **Reset**: `proc_reset` pone todos los latches en NOP/burbuja y PC=0.
- **HALT drain**: el HALT viaja por todo el pipeline y cuando llega a WB, lo mata. Las
  instrucciones anteriores completan normalmente.
Sin vaciar el pipeline, instrucciones de un programa anterior podrían seguir ejecutándose
después de cargar uno nuevo.

### d. ¿Y la memoria de programa?
**No.** La memoria de instrucciones se SOBREESCRIBE durante la carga (comando Load). Las
instrucciones se cargan desde la dirección 0. El HALT del nuevo programa detiene la ejecución
antes de llegar a instrucciones viejas que hayan quedado después. Si el nuevo programa es más
corto que el anterior, las direcciones no usadas quedan con instrucciones viejas pero nunca
se ejecutan.

### e. ¿Qué sucede si en mi memoria no se encuentra una instrucción de parada?
El procesador sigue ejecutando lo que haya después del programa: ceros (que decodifican
como NOP, sección 7) o basura de un programa anterior. En **modo continuo**, nunca para
(halt_done nunca se activa) y la Debug Unit se queda esperando eternamente. La interfaz
hará timeout a los 30 segundos. En **modo paso a paso**, podés seguir avanzando y viendo
qué pasa (el PC avanza de a 4 y da la vuelta por el wrap de la imem: usa `pc[9:2]`,
1 KB). Detalle fino: incluso CON halt, las palabras post-halt entran al pipeline pero
son inertes (sección 18.2); y si hacés step DESPUÉS del halt, sí ejecutan (18.4).

**Solución:** siempre poné `halt` al final de tus programas.

### f. ¿Cuál es el camino crítico de mi sistema?
Ver sección 32.

### g. ¿Este camino crítico genera Skew? ¿Qué consecuencias?
Ver sección 32.

---

## 32. CAMINO CRÍTICO, SKEW, FRECUENCIA

### 32.0. Teoría de timing primero (setup, hold, slack, skew, jitter)

Todo flip-flop tiene dos reglas temporales respecto al flanco de clock:

- **t_setup:** el dato tiene que estar ESTABLE desde este tiempo ANTES del flanco.
- **t_hold:** el dato tiene que SEGUIR estable hasta este tiempo DESPUÉS del flanco.

Entre dos flip-flops cualesquiera hay lógica combinacional con su retardo. Para que
el sistema funcione a un período T:

```
SETUP (camino máximo):   T ≥ t_clk-q + t_lógica,máx + t_setup
HOLD  (camino mínimo):   t_clk-q + t_lógica,mín ≥ t_hold
```

- **Slack** = cuánto margen sobra. **WNS** (Worst Negative Slack) es el peor slack de
  setup de todo el diseño: si WNS > 0, todos los caminos cumplen. **WHS** es el peor
  de hold (viene de caminos demasiado CORTOS/rápidos — se arregla agregando retardo,
  no bajando la frecuencia; Vivado lo hace solo).
- **Skew:** diferencia de llegada del clock a dos flip-flops. El skew positivo (el
  clock llega antes al FF origen que al destino) le resta margen al setup. En FPGA el
  clock va por redes dedicadas (BUFG) con skew típico < 100 ps, despreciable — SIEMPRE
  que el clock no pase por lógica. Por eso la consigna prohíbe intervenirlo y por eso
  usamos `clock_enable` (señal de datos) en vez de clock gating.
- **Jitter:** variación del período del oscilador/MMCM ciclo a ciclo. Vivado lo descuenta
  del margen automáticamente; con el oscilador de la placa es chico.

Traducción a este TP: el único reloj entra por el pin W5 y va directo a todos los
módulos; no hay clocks derivados ni gating → skew y jitter no son un problema de
diseño, solo hay que verificar que el camino combinacional más largo (setup) cierre
a la frecuencia elegida.

### 32.1. ¿Cuál es el camino crítico?
El camino más largo entre dos flip-flops en este diseño probablemente está en la etapa EX:

```
Regfile (lectura) → Forwarding Mux → ALU (32-bit add/sub/shift) → Branch compare
                                                                  → PC Mux
```

O alternativamente:
```
ID/EX latch → Forwarding Mux → ALU → Branch target adder → PC Mux → PC reg
```

Este camino es más largo que los de IF (solo hay una lectura de BRAM asincrónica y un sumador
de PC+4), MEM (solo lectura/escritura de memoria), o WB (solo un mux y escritura del
regfile).

En Vivado, después de implementar, podés ver el timing report: Reports → Timing → Report
Timing Summary. Te va a decir cuál es el Worst Negative Slack (WNS). Si WNS > 0, el diseño
cierra timing a la frecuencia del clock.

### 32.2. ¿Genera Skew?
El skew es la diferencia en el tiempo de llegada del clock a distintos flip-flops. En una
FPGA, las redes de clock globales (BUFG) están diseñadas para minimizar el skew (típicamente
< 100 ps). Un pipeline bien diseñado con clock enable (no clock gating) no debería tener
problemas de skew significativos.

El verdadero problema de skew aparece si:
- Usás clocks derivados de lógica (flip-flops como generadores de clock).
- Hacés clock gating sin BUFGCE.
- Tenés dominios de clock múltiples sin sincronización.

En este diseño **ninguna de esas cosas ocurre** (el clock es directo, el enable es una señal
de datos). El skew no debería ser un problema.

### 32.3. Frecuencia de funcionamiento óptima
Después de sintetizar e implementar en Vivado:
1. Mirá el WNS (Worst Negative Slack) en el timing report.
2. Si WNS = 0.2 ns y tu período es 10 ns (100 MHz), tu frecuencia máxima teórica es
   1 / (10 - 0.2) ns ≈ 102 MHz.
3. Si WNS < 0, el diseño NO cierra timing a esa frecuencia. Tenés que bajar la frecuencia
   (aumentar el período) o pipelinear más (dividir la etapa EX en dos, por ejemplo —
   pero eso excede este TP).

Para una Basys 3 (Artix-7, speed grade -1), un pipeline RISC-V simple como este debería
cerrar timing cómodamente a 50-80 MHz. A 100 MHz quizás junte, quizás no, dependiendo de
la optimización de Vivado y de si las memorias son BRAM o distributed.

### 32.4. Aplicar la frecuencia en Vivado
En el constraints, cambiá el período del clock:
```
create_clock -period 20.000 -name sys_clk [get_ports clk]   # 50 MHz
create_clock -period 12.500 -name sys_clk [get_ports clk]   # 80 MHz
```
Y ajustá `CLOCK_FREQ` en `top.v` para que coincida (el baud rate generator depende de eso).
Si cambiás la frecuencia del clock del sistema, el baud rate cambia. Podés:
1. Mantener el clock de la placa y usar el Clock Wizard para el baud rate.
2. O ajustar `CLOCK_FREQ` y `BAUD_RATE` para que el divisor dé un número entero razonable.

Ejemplo: CLOCK_FREQ = 100_000_000, BAUD_RATE = 19200 → DIVISOR = 100e6/(19200×16) - 1 = 324.
La división no es exacta (324.52), pero el error es < 0.2% → funciona igual.

## 32-BIS. MÉTRICAS DE VIVADO (la consigna pide "generar métricas de funcionamiento")

Después de Synthesis + Implementation, estas son las métricas a reportar y dónde
salen:

| Métrica | Qué es | Dónde se ve |
|---------|--------|-------------|
| **LUT utilizadas** | Lógica combinacional usada | Report Utilization |
| **FF utilizados** | Registros (latches del pipeline, FSM, regfile si va a FFs) | Report Utilization |
| **LUTRAM / BRAM** | Cómo se implementaron imem/dmem/regfile | Report Utilization (Memory) |
| **WNS / WHS** | Peor slack de setup / hold | Report Timing Summary |
| **Fmax estimada** | 1 / (T − WNS) si WNS>0 | se calcula del timing |
| **Potencia estimada** | Consumo estático + dinámico | Report Power (estimación, no medición) |

**Qué esperar (orden de magnitud, el número real sale del report):** un pipeline
RV32I chico como este suele quedar en unas pocas miles de LUTs y unos cientos de FFs
en un Artix-7 (la Basys 3 tiene 33.280 celdas lógicas: sobra). Las memorias con
lectura asincrónica (imem, dmem, regfile) se implementan como **LUTRAM** (RAM
distribuida), no BRAM — es lo correcto para este diseño (ver 36).

**Para la entrega, reportar:** captura del Timing Summary (WNS>0 a la frecuencia
elegida), tabla de utilización, y la frecuencia final aplicada en el XDC con su
justificación (secciones 32.3/32.4 y 37).

---

## 33. POSIBLES EXTENSIONES

Ideas que van más allá de la consigna pero suman:

- **Soporte para AUIPC** (suma PC + inmediato, útil para código posición-independiente).
- **Instrucciones de salto condicional con signo** (blt, bge, bltu, bgeu): solo hay que
  decodificar funct3 y usar SLT/SLTU en la ALU en vez de SUB.
- **Forwarding desde MEM a EX para loads** (sin stall en load-use): requiere forwarding del
  dato de memoria un ciclo antes. Necesita un latch extra o timing más agresivo.
- **Branch prediction estática** (backward taken, forward not taken): reduce la penalidad de
  branches en loops.
- **Detección de HALT en IF** y parada inmediata: no haría falta drenar si vaciamos el
  pipeline por atrás.
- **Interfaz gráfica (TUI con `curses` o GUI con `tkinter`):** mostrás los registros y la
  memoria en tiempo real, con colores.
- **Watchpoints:** la Debug Unit podría comparar valores de registros/memoria y frenar cuando
  se cumple una condición.
- **Más periféricos:** GPIO, timers, salidas a 7-segmentos para visualizar sin PC.

---

## 34. TROUBLESHOOTING / ERRORES COMUNES

### "La interfaz no conecta / timeout"
- ¿Está bien el puerto COM? (`python interface.py COM5` o el que corresponda).
- ¿El baudrate coincide? El `top.v` y la `interface.py` usan 19200.
- **¿El clock de la placa coincide con `CLOCK_FREQ`?** Este es el error #1. `top.v`
  trae `CLOCK_FREQ = 50_000_000` (igual que tu TP2). Si tu placa es la Basys 3
  (oscilador de 100 MHz) y no usás Clock Wizard, el baud rate real sale el DOBLE
  (~38.6 kHz) y la PC recibe basura o nada. Solución: `CLOCK_FREQ = 100_000_000`
  en `top.v`, o Clock Wizard a 50 MHz (sección 36). Ver la cuenta en 2B.5.
- ¿Está cargado el bitstream correcto?

### "El primer run anda, el segundo da cualquier cosa"
Es el comportamiento esperado, no un bug: después del HALT el PC quedó en `H+16` y
los latches tienen palabras post-halt (sección 18). Un `C` nuevo continúa desde ahí.
**Flujo correcto para re-correr: `reset` y después `run`** (o `load`, que resetea
solo). Si hacés `step` y después `run`, la ejecución continúa desde donde quedó —
eso es válido y útil para debuggear.

### "El procesador no hace nada en step"
- ¿`clock_enable` está llegando? Si los LEDs están conectados, deberías ver el LED de enable
  titilar.
- ¿La Debug Unit está en el estado correcto?
- En simulación, ¿`dut.clock_enable` se pone en 1?

### "Los registros dan 0 o valores incorrectos"
- ¿El forwarding está funcionando? Probá `test_aritmetica.asm` y verificá que x3 = 30.
- ¿El banco de registros está escribiendo? Verificá `wb_reg_write` en el wave.
- ¿El HALT está matando instrucciones antes de que escriban? Revisá la secuencia de drenado.

### "El branch no salta"
- ¿El inmediato B-type está bien generado? El offset es en bytes, el bit 0 siempre es 0.
  Verificá con `assembler.py --print` que el encoding del branch sea correcto.
- ¿El PC se actualiza con `jump_target`? En el wave, `pc_src` debería ponerse en 1 cuando
  el branch está en EX.

### "El programa se cuelga (loop infinito)"
- ¿Falta `halt` al final? Si no hay halt, el procesador sigue ejecutando lo que haya en
  memoria (basura).
- ¿El branch está saltando a una dirección incorrecta? Verificá el offset en el assembler.
- En step mode, ¿halt_done se activa en algún momento? Debería después de ~14 ciclos para
  programma_tb.

### "La síntesis falla o el timing no cierra"
- ¿Usaste `$readmemh` en el initial block? Para síntesis, comentá esa línea (es solo para
  simulación). En la FPGA, la memoria se carga por UART.
- ¿Las memorias infirieron correctamente? Revisá el report de utilización: si la imem usó
  LUTs en vez de BRAM, podés forzar BRAM con attributes: `(* ram_style = "block" *)`.

### "No encuentro el error"
- Corré el golden model con tu programa: `python pipeline_sim.py mi_programa.asm --trace`.
  Compará ciclo a ciclo con la simulación de Vivado o con los dumps de la FPGA.
- Si el golden model da OK pero la FPGA no, el error está en un cableado o en una diferencia
  sutil de comportamiento del hardware (ej: reset incompleto, latch que no se flushea bien).
- Agregá `$display` en el testbench para debuggear.

---
## 35. APÉNDICE: ENCODING DE INSTRUCCIONES RISC-V (TODOS LOS FORMATOS)

Para debuggear el assembler o verificar a mano, acá están los formatos exactos:

### R-type: `funct7 | rs2 | rs1 | funct3 | rd | opcode`
```
31:25    funct7    (7b)  0000000 salvo sub(0100000) y sra(0100000)
24:20    rs2       (5b)  segundo operando fuente
19:15    rs1       (5b)  primer operando fuente
14:12    funct3    (3b)  variante de la operación
11:7     rd        (5b)  registro destino
6:0      opcode    (7b)  0110011

funct3: 000=add/sub, 001=sll, 010=slt, 011=sltu,
        100=xor, 101=srl/sra, 110=or, 111=and
```

### I-type: `imm[11:0] | rs1 | funct3 | rd | opcode`
```
31:20    imm[11:0] (12b) inmediato con signo
19:15    rs1       (5b)  registro base
14:12    funct3    (3b)  variante
11:7     rd        (5b)  destino
6:0      opcode    (7b)  0010011(ALU) o 0000011(load) o 1100111(jalr)

Shifts(slli/srli/srai): bits [31:25] son funct7(0000000/0100000), [24:20] es shamt.
Loads: funct3 = 000=lb, 001=lh, 010=lw, 100=lbu, 101=lhu.
```

### S-type: `imm[11:5] | rs2 | rs1 | funct3 | imm[4:0] | opcode`
```
31:25    imm[11:5] (7b)  parte alta del offset
24:20    rs2       (5b)  dato a guardar (store data)
19:15    rs1       (5b)  base
14:12    funct3    (3b)  000=sb, 001=sh, 010=sw
11:7     imm[4:0]  (5b)  parte baja del offset
6:0      opcode    (7b)  0100011
```

### B-type: `imm[12|10:5] | rs2 | rs1 | funct3 | imm[4:1|11] | opcode`
```
31       imm[12]   (1b)  bit 12 del offset
30:25    imm[10:5] (6b)  bits 10:5
24:20    rs2       (5b)  segundo comparando
19:15    rs1       (5b)  primer comparando
14:12    funct3    (3b)  000=beq, 001=bne
11:8     imm[4:1]  (4b)  bits 4:1
7        imm[11]   (1b)  bit 11 (sí, reordenado)
6:0      opcode    (7b)  1100011
El bit 0 del offset SIEMPRE es 0 (implícito). Offset = {instr[31],instr[7],instr[30:25],instr[11:8],1'b0}.
```

### U-type: `imm[31:12] | rd | opcode`
```
31:12    imm[31:12](20b) inmediato (bits superiores)
11:7     rd        (5b)  destino
6:0      opcode    (7b)  0110111(lui)
```

### J-type: `imm[20|10:1|11|19:12] | rd | opcode`
```
31       imm[20]   (1b)
30:21    imm[10:1] (10b)
20       imm[11]   (1b)
19:12    imm[19:12](8b)
11:7     rd        (5b)  destino (link register)
6:0      opcode    (7b)  1101111(jal)
Bit 0 implícito en 0. Offset = {instr[31],instr[19:12],instr[20],instr[30:21],1'b0}.
```

### Ejemplos de encodings (verificados con assembler.py):
```
addi x1, x0, 5    → 0x00500093
lw   x4, 0(x0)    → 0x00002203
sw   x3, 0(x0)    → 0x00302023
beq  x3, x5, +8   → 0x00518463
jal  x1, +12      → 0x00C000EF
jalr x0, 0(x1)    → 0x00008067
halt              → 0x00000073
nop               → 0x00000013
li   x5, 100      → 0x06400293  (addi x5,x0,100)
li   x6, 0x12345  → 0x00012337  (lui) + 0x... (addi)
```

---

## 36. IP CORES DE VIVADO QUE SIRVEN PARA ESTE TP

La consigna dice: "Investiguen herramientas que brinda Vivado (IPCores para las memorias,
Clock Wizard)". Acá va la posta:

### Block Memory Generator (para reemplazar las memorias de Verilog)

Si querés usar BRAM (bloques de hardware) en vez de distributed RAM (LUTs):
1. IP Catalog → Block Memory Generator.
2. Memory Type: True Dual Port RAM.
3. Port A: ancho de palabra = 32 bits, profundidad = 256 (para imem, 1KB).
4. Port B: ancho de palabra = 32 bits, profundidad = 256.
5. Operating Mode: Write First / No Change.
6. Enable Pin: activado (lo conectás a clock_enable para la dmem).

**OJO:** la lectura en BRAM es SINCRÓNICA (tarda 1 ciclo). Si usás BRAM para la imem:
- IF tarda 2 ciclos: ciclo 1 = mandás dirección, ciclo 2 = recibís instrucción.
- Necesitás rediseñar el datapath (agregar un latch de "siguiente PC").
**Para este TP recomiendo memoria distribuida (array de Verilog simple), que es más
sencilla y no tiene latencia de lectura.**

Para la dmem, el puerto de debug podría ser el segundo puerto del BRAM (True Dual Port) en
vez del mux de direcciones que usamos. Así la Debug Unit lee por un puerto mientras el
procesador usa el otro (más limpio, pero requiere que ambos estén activos al mismo tiempo).

### ¿Es Block Memory 100% necesaria? Análisis de simultaneidad de acceso

Circula por foros la idea de que "el Block Memory Generator es la única forma eficiente
de que el procesador y la UART accedan a la memoria simultáneamente sin tocar el clock".
Es cierta **solo si los dos agentes acceden AL MISMO TIEMPO**. En este diseño eso no
ocurre nunca, por construcción. La prueba es la tabla de acceso a memoria por estado de
la FSM de la Debug Unit:

| Estado FSM | clock_enable | Procesador lee imem/dmem | Debug Unit ESCRIBE imem | Debug Unit LEE dmem/regfile/latches |
|------------|--------------|--------------------------|-------------------------|-------------------------------------|
| IDLE       | 0 | parado (lecturas inertes) | no | no |
| LOAD_N / LOAD_DATA | 0 | parado (IF/ID no latcha) | **SÍ** | no |
| RUN_CONT   | 1 | **SÍ (ejecutando)** | no | no |
| STEP       | pulso 1 ciclo | **SÍ (1 ciclo)** | no | no |
| DUMP_*     | 0 | parado (escrituras gateadas) | no | **SÍ** |
| RESET      | 0 | en reset | no | no |

Los dos agentes son **mutuamente excluyentes en el tiempo**: la Debug Unit toca memoria
solo cuando el procesador está frenado (`clock_enable = 0`), y el procesador ejecuta
solo cuando la Debug Unit no toca nada. Esto no es casualidad: los modos de operación
que pide la consigna lo imponen — el continuo dumpea DESPUÉS del halt, y el paso a paso
dumpea ENTRE pasos, siempre con el datapath frenado. Y "sin tocar el clock" se cumple:
el clock corre libre para todos los módulos siempre (sección 4.1); lo que se inhibe es
el avance del datapath, que de todos modos es obligatorio para el modo step.

**¿Y físicamente, la LUTRAM no se queja de un escritor y un lector?** No: la RAM
distribuida de Xilinx (LUTRAM) es exactamente esto — escritura SINCRÓNICA + lectura
ASINCRÓNICA, con múltiples puertos de lectura si hace falta (primitivas RAM64M/RAM256X1D).
Nuestras tres memorias encajan en ese patrón:

| Memoria | Tamaño | Puertos | Inferencia | Costo aprox. en LUTs |
|---------|--------|---------|------------|----------------------|
| imem    | 256×32b = 8 Kb | 1 lectura async (IF) + 1 escritura sync (DU) | LUTRAM | ~128 (8 Kb ÷ 64 b/LUT) |
| dmem    | 1024×8b = 8 Kb | 1 lectura async + 1 escritura sync (byte lanes) + 1 lectura async (DU) | LUTRAM | ~300-500 (byte-write agrega lógica) |
| regfile | 32×32b = 1 Kb | 3 lecturas async + 1 escritura sync | LUTRAM/FFs | ~100-300 |

Total: del orden de **mil LUTs sobre 20.800 disponibles** en el xc7a35t de la Basys 3
(~5%). No hay problema de eficiencia que resolver.

**¿Cuándo SÍ sería necesaria la BRAM?**
1. **Memorias grandes** (decenas de KB): la LUTRAM comería demasiadas LUTs; la BRAM es
   hardware dedicado "gratis" (el xc7a35t tiene 50 bloques de 36 Kb = 225 KB).
2. **Debug EN VIVO** (leer memoria mientras el procesador CORRE): ahí sí hay acceso
   simultáneo real → True Dual Port BRAM es la solución limpia. La consigna no lo pide:
   pide continuo (dump al final) y paso a paso (dump entre pasos).
3. **Presión de área/timing** en un diseño grande: no es el caso.

**¿Y cuánto COSTARÍA usar BRAM acá?** La lectura de BRAM es sincrónica (1 ciclo de
latencia), así que habría que rediseñar el pipeline por cero beneficio funcional:
- imem en BRAM → IF tarda 2 ciclos → rediseñar fetch y aumentar la penalidad de salto.
- dmem en BRAM → el dato del load llega 1 ciclo más tarde → el load-use pasa a 2 stalls
  y hay que rehacer el forwarding MEM/WB→MEM.
- regfile NO puede ir a BRAM: la lectura asincrónica (ID + bypass WB→ID) es esencial.

**Conclusión (decisión documentada, como pide la consigna):** se evaluó Block Memory
Generator y se JUSTIFICÓ no usarla: no hay acceso simultáneo a memoria (ver tabla), la
LUTRAM cubre el patrón de acceso por ~5% del área, y la latencia de lectura de la BRAM
obligaría a rediseñar el pipeline. Si mañana se agrega debug en vivo o memorias
grandes, la BRAM True Dual Port es el camino (pasos de configuración arriba).

### Clock Wizard
1. IP Catalog → Clocking Wizard.
2. Primary input clock: el reloj de tu placa (ej. 100 MHz en Basys3).
3. Output clock: la frecuencia que quieras (ej. 50 MHz o 25 MHz).
4. Reset polarity: Active High.
5. **Conectá la señal `locked`** al reset del sistema: mantené todo en reset hasta que `locked`
   indique que el MMCM se estabilizó.

**IMPORTANTE:** Si usás Clock Wizard, la frecuencia del `baud_rate_generator` debe coincidir
con el clock de salida del Wizard (actualizá el parámetro `CLOCK_FREQ`).

---

## 36-BIS. NOTAS DE ESTILO VERILOG Y QUÉ INFIERE LA SÍNTESIS

Decisiones de estilo del código y la teoría detrás (útiles si te preguntan "¿por qué
escribiste así?"):

**1. `<=` (non-blocking) en lo secuencial, `=` (blocking) en lo combinacional.**
Los `always @(posedge clk)` usan non-blocking: modela que TODOS los flip-flops se
actualizan "al mismo tiempo" con los valores del ciclo anterior (evita carreras en
simulación: sin `<=`, el orden de evaluación de los always cambiaría el resultado).
Los `always @(*)` usan blocking con **asignaciones por defecto antes del case**
(ej. `control_unit`): así toda salida tiene valor en todas las ramas y la síntesis
NO infiere latches. Un latch inferido acá sería un bug silencioso (nivel, no flanco).

**2. Memorias como arrays de registros → LUTRAM.** `imem`, `dmem` y `regfile` se
leen asincrónicamente (`assign x = mem[i]`), así que Vivado las implementa con RAM
distribuida (LUTs), no BRAM: la BRAM de Artix-7 solo tiene lectura SINCRÓNICA (1
ciclo de latencia), que rompería el esquema de IF y de forwarding en 1 ciclo. Para
1 KB es lo correcto; para memorias grandes habría que pasar a BRAM y rediseñar
(sección 36).

**3. El regfile: lectura asincrónica, escritura sincrónica.** Es el esquema
estándar: ID necesita los operandos en el mismo ciclo (lectura async), pero la
escritura desde WB debe ocurrir en un flanco bien definido (sync) para que el
orden del pipeline se respete. El bypass WB→ID (sección 4.6) resuelve la colisión
lectura-escritura del mismo ciclo sin doble puerto de escritura ni flanco negativo.

**4. FSM con estados como `localparam` y un solo always.** La debug unit usa el
estilo "registered outputs": todo se asigna dentro del always de clock (por eso es
Moore, 2B.6). Vivado elige la codificación de estados (one-hot para FSMs chicas);
se puede forzar con `(* fsm_encoding = "..." *)` si hiciera falta.

**5. `default:` en todos los case.** La Control Unit, la ALU y el imm generator
tienen default explícito → cualquier instrucción desconocida (memoria en cero,
basura post-halt) se comporta como NOP. Es la red de seguridad que hace que el
sistema nunca haga algo impredecible con entradas inesperadas.

---

## 37. GUÍA DE TIMING EN VIVADO PASO A PASO

### 37.1. Síntesis
Flow Navigator → Synthesis → Run Synthesis. Revisá warnings.

### 37.2. Implementación
Flow Navigator → Implementation → Run Implementation.

### 37.3. Reporte de Timing
Reports → Timing → Report Timing Summary.

Buscá el **Worst Negative Slack (WNS)** en el summary:
- WNS > 0 ns: el diseño cierra timing a la frecuencia actual. OK.
- WNS < 0 ns: no cierra. Bajá la frecuencia o mejorá el diseño.

Worst Hold Slack (WHS) también debería ser > 0. Si WHS < 0, hay hold violations.

### 37.4. Camino crítico
En el report, expandí el path con peor slack. Buscá:
- **Start Point:** qué flip-flop dispara la señal.
- **End Point:** qué flip-flop la recibe.
- **Logic Levels:** cuántos niveles de LUTs hay (menos = más rápido).
- **Data Path Delay:** cuánto tarda la lógica combinacional.

Si ves que el camino crítico pasa por `alu.a → alu.result → branch_compare → pc_src → PC`,
confirmás que EX es la etapa más lenta (como esperábamos).

### 37.5. Skew
Reports → Timing → Report Clock Networks. El skew entre flip-flops del mismo dominio de
clock debería ser < 0.1 ns en una placa como la Basys 3. Si es mayor, revisá que no estés
gatedeando el clock (BUFGCE sin control) o usando clocks derivados de lógica.

### 37.6. Ajustar la frecuencia
En el constraints, cambiá el período:
```
create_clock -period 20.000 -name sys_clk [get_ports clk]    # 50 MHz
create_clock -period 10.000 -name sys_clk [get_ports clk]    # 100 MHz intento
```
Re-implementá y verificá WNS. Andá bajando hasta que WNS > 0 con un margen razonable (0.1 ns).

---

## 38. CHECKLIST FINAL ANTES DE ENTREGAR

Estado de verificación (los que ya están verificados por software tienen la marca):

- [x] El golden model (`pipeline_sim.py`) pasa los 5 `.asm` de prueba con los
      resultados esperados (programa_tb 14 ciclos, aritmetica 19, memoria 21,
      saltos 44, fibonacci 98 — ver tabla CPI en 2B.2).
- [x] El assembler regenera `sim/program.hex` idéntico al que usa el testbench
      (`python assembler.py sim/programa_tb.asm` → diff vacío).
- [x] Los encodings de la sección 35 coinciden con la salida del assembler.
- [x] Los valores esperados escritos en los comentarios de los `.asm` coinciden
      con lo que produce el golden model (fueron corregidos donde no).
- [ ] El testbench en Vivado pasa con 0 errores (`tb_processor.v`).
- [ ] La síntesis completa sin errores críticos (warnings aceptables).
- [ ] El timing cierra (WNS > 0) a la frecuencia elegida.
- [ ] La UART funciona: `interface.py` conecta y no da timeout en `dump`.
- [ ] Comando `load` + `run` de fibonacci.asm muestra 0,1,1,2,3,5,8,13,21,34 en memoria.
- [ ] Comando `step` avanza de a 1 ciclo mostrando latches consistentes.
- [ ] Comando `reset` vuelve PC a 0 y vacía el pipeline.
- [x] El clock de la placa NO está gated: no existe ningún `assign ... = clk & ...`;
      el datapath se frena solo con `clock_enable` (consigna cumplida).
- [x] Las preguntas de la consigna están respondidas (sección 31 + 18 y 32).
- [x] Las decisiones de diseño están justificadas (sección 4).
- [ ] `CLOCK_FREQ` de `top.v` coincide con el clock REAL de tu placa (2B.5).
- [x] El informe cubre todos los módulos y su funcionamiento.

---

## 39. PREGUNTAS DE DEFENSA ORAL (FAQ CON RESPUESTAS CORTAS)

Preparación para el coloquio: cada pregunta apunta a la sección que la desarrolla.

1. **¿Por qué 5 etapas?** — División natural del trabajo (fetch, decode, execute,
   memory, write-back), la de P&H y la consigna. Más etapas = más speedup pero más
   riesgos y overhead. (2B.1)
2. **¿Cuál es el speedup real?** — CPI medido entre 1.17 y 1.76 según el programa;
   el throughput se acerca a 1 instr/ciclo en programas largos. (2B.2, 2B.7)
3. **¿Qué riesgos hay y cómo los resolvieron?** — Estructurales: casi ninguno
   (Harvard: imem≠dmem; bypass en el regfile). De datos: forwarding EX/MEM y MEM/WB
   a EX, bypass WB→ID, forwarding MEM/WB→MEM para stores. Load-use: único stall,
   1 ciclo. De control: predicción no-tomado, flush de 2 etapas. (2B.3, 17)
4. **¿Por qué EX/MEM tiene prioridad sobre MEM/WB en el forwarding?** — Porque el
   productor más nuevo es el que tiene el valor válido. (14)
5. **¿Por qué los branches se resuelven en EX y no en ID?** — Simplicidad: la ALU ya
   compara y el forwarding viene gratis. En ID ahorraría 1 ciclo por salto pero
   exigiría comparador + forwarding + sumador de target en ID, alargando el camino
   crítico. What-if medido: fibonacci bajaría de 98 a 89 ciclos. (4.2)
6. **¿Diferencia entre stall y flush?** — Stall: congelar y esperar un dato
   (load-use). Flush: matar instrucciones del camino equivocado (salto tomado,
   HALT en ID). (15-BIS)
7. **¿Qué pasa con `lw x0, 0(x0)`?** — Nada útil pero nada roto: rd=0 → la hazard
   unit no genera stall, el regfile nunca escribe x0. (2B.4)
8. **¿Por qué NOP = `addi x0, x0, 0` (0x13)?** — Es una instrucción real sin efectos
   colaterales: la burbuja perfecta. (2B.4)
9. **¿Por qué la imem se indexa con `pc[9:2]`?** — El PC es dirección de byte; las
   palabras son de 4 bytes (bits [1:0] siempre 0) y hay 256 palabras → 8 bits de
   índice. (10)
10. **¿Por qué lectura asincrónica de memorias?** — IF, ID y el forwarding necesitan
    el dato en el mismo ciclo. La BRAM solo lee síncrona (1 ciclo de latencia), así
    que se usa LUTRAM. Para 1 KB, sobra. (36, 36-BIS)
11. **¿Qué pasa si llega un comando UART desconocido?** — La FSM en IDLE lo ignora
    (default del case). (19)
12. **¿El clock se corta en algún momento?** — Nunca. Se habilita/inhibe el AVANCE
    con `clock_enable` (señal de datos). Cero clock gating: la consigna lo prohíbe
    y además evita skew. (4.1, 32.0)
13. **¿Qué pasa si el programa no tiene halt?** — Ejecuta lo que sigue en memoria
    (ceros = NOPs, o basura vieja). En continuo la interfaz hace timeout a los 30 s;
    en step seguís viendo todo. (31.e, 18.4)
14. **¿Por qué el reset carga NOPs en los latches?** — Para que el pipeline arranque
    vacío: ninguna señal de control espuria puede escribir registros o memoria. (12)
15. **¿Por qué escritura del regfile sincrónica pero lectura asincrónica?** — La
    escritura debe ocurrir en un flanco definido (orden del pipeline); la lectura se
    necesita combinacional en ID. Es el esquema estándar. (9, 36-BIS)
16. **¿En qué se diferencia de P&H?** — `alu_op` de 3 bits con código propio para
    LUI; `lw;sw` sin stall gracias al forwarding MEM/WB→MEM; jal/jalr/branches
    uniformes en EX; HALT custom viajando por el pipeline; mux de debug de 78
    palabras. (4, 6)
17. **¿Accesos desalineados?** — Funcionan natural (la dmem es array de bytes); en
    RV32I real no están garantizados. Los programas de prueba son alineados. (2B.8)
18. **¿Cuál es el camino crítico?** — Etapa EX: latch ID/EX → mux de forwarding →
    ALU → comparación de branch → muxes de PC. Se confirma con el timing report. (32)
19. **¿Cómo verificaron que funciona?** — Golden model ciclo a ciclo (nivel 1),
    testbench RTL (nivel 2), y en la FPGA diff del dump contra el modelo (nivel 3).
    Ningún bug debería llegar al nivel 3. (26.1)
20. **¿Cuánto tarda cargar/ejecutar/dumpear fibonacci?** — ~32 ms la carga por UART,
    ~2 µs la ejecución @50 MHz, ~163 ms el dump. La UART es el cuello de botella:
    por eso el dump se pide a demanda. (2B.5, 20.3)
21. **¿Qué pasa si mando `run` dos veces seguidas?** — La segunda continúa desde
    PC = halt+16 con los latches post-halt (inertes pero sin reset). Para re-correr
    limpio: `reset` + `run`, o `load` (que resetea solo). (18.5)
22. **¿Qué es la Debug Unit en términos de teoría?** — Una FSM de Moore de 9
    estados con salidas registradas. El "ciclo extra" de reacción al halt_done es el
    precio de Moore; a cambio, las salidas son limpias. (2B.6, 18.3)
23. **¿Por qué 19200 baudios si el error es 0.47%?** — UART tolera mientras el
    desfasaje acumulado en 10 bits < ½ bit (5%); 0.47% es 10× menor. Sobremuestreo
    16× muestrea en el centro del bit. (2B.5)
24. **¿Qué pasaría si dos stores escriben la misma dirección seguidos?** — El
    segundo pisa al primero, como debe ser: ejecutan en orden por el pipeline y la
    dmem escribe en el flanco de su etapa MEM. (11)
25. **¿Por qué no usaron Block Memory Generator (BRAM)? ¿No hace falta para que el
    procesador y la UART accedan a la vez?** — No hay acceso simultáneo: la Debug
    Unit toca memoria solo con el procesador frenado (continuo dumpea tras el halt,
    step dumpea entre pasos). La LUTRAM hace escritura síncrona + lectura
    asincrónica nativamente y cuesta ~5% del área. La BRAM lee síncrona (1 ciclo de
    latencia) y obligaría a rediseñar el pipeline. Se evaluó y se justificó (36).

---

## CONCLUSIÓN

Este TP integra TODO lo que viste en la materia:

- Del **TP1:** la ALU (ahora de 32 bits con más operaciones).
- Del **TP2:** la UART (reusada tal cual).
- Del **teórico clase 1 y 2:** ISA RISC-V, formatos de instrucción.
- Del **teórico clase 3:** pipeline, etapas, datapath, riesgos.
- De **Patterson & Hennessy cap 4:** forwarding, stalls, hazard detection, branch resolution.
- De **FSM** (`5 - Maquinas de Estado Finitas`): la Debug Unit es una FSM completa.
- De **FPGA** (`1 - FPGAintro`, `2 - Arquitectura FPGAs Xilinx`): implementación en Vivado.

Si entendiste todo lo que está acá, corriste el golden model, pasaste el testbench y
sintetizaste sin errores, el diseño es sólido. El resto es pelearse con los cables, el
puerto serie y el timing — lo de siempre en FPGA.

**El pipeline, los riesgos, el forwarding, el control — todo lo central de la materia — 
ya lo manejás. Este TP es la culminación de Arquitectura de Computadoras.**

Éxitos.

---

> **TP Final — Arquitectura de Computadoras — 2025**
> Todo el código en `TP_Final/verilog/`, tests en `TP_Final/python/` y `TP_Final/sim/`,
> programas en `TP_Final/programs/`, y este informe en `TP_Final/INFORME_TP_FINAL.md`.
> 
> Carpeta de la materia: `E:\Universidad\Arquitectura de Computadoras`
> Referencias teóricas citadas: Patterson & Hennessy cap 4, Pong Chu UART, FSM slides,
> RISC-V ISA, tus apuntes de clase (clase2.md, clase3.md), TP1 y TP2.

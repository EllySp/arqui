# ARQUITECTURA DE PROCESADOR RISC-V SEGMENTADO


## Arquitectura General del Sistema


El sistema implementa una arquitectura Harvard segmentada en cinco etapas, separando físicamente la memoria de instrucciones (Instruction Memory) de la memoria de datos (Data Memory). El ecosistema se divide en dos grandes dominios que se comunican exclusivamente a través de un bus serial (UART) a 19200 baudios. En el lado del software (PC), un ensamblador traduce el código fuente en texto plano a lenguaje de máquina, empaquetándolo en tramas de bytes. En el lado del hardware (FPGA), una Debug Unit operando como una máquina de estados finitos (FSM) intercepta estos bytes, inyecta las instrucciones directamente en la memoria del procesador paralizado, y administra las señales de control globales como el clock_enable para permitir una ejecución continua o paso a paso.

## Etapas del Pipeline


El datapath del procesador está dividido por registros intermedios (latches) que permiten el procesamiento simultáneo de múltiples instrucciones. Cada etapa tiene una responsabilidad física bien definida, a continuacion explico las mismas:

La etapa de **Instruction Fetch (IF)** arranca cuando el Program Counter envía su dirección a la `Instruction Memory`, la cual responde asincrónicamente entregando los 32 bits crudos del código. En ese mismo instante, un sumador de hardware dedicado ya está calculando la dirección PC + 4 para saber la direccion del próximo ciclo. Si la lógica combinacional de la `Hazard Unit` detecta una colisión de datos inminente más adelante, el Program Counter se congela físicamente, lo que obliga a esta etapa a retener la instrucción actual en el latch IF/ID justo en el flanco del reloj, por lo que impedimos que avance nueva información al pipeline.

Al entrar a **Instruction Decode (ID)**, el hardware separa los 32 bits. La `Control Unit` recibe únicamente los 7 bits del opcode y en base a este se prenden o apagan instantáneamente todas las líneas de control del datapath (como mem_read o reg_write). Al mismo tiempo, el `Immediate Generator` agarra los fragmentos desordenados para reconstruir un número de 32 bits con signo extendido. En paralelo, los campos **rs1** y **rs2** de 5 bits se utilizan estrictamente como coordenadas espaciales para que el `Register File` extraiga los valores asincrónicamente. Si la etapa final (WB) está escribiendo un dato en ese mismo ciclo en la misma coordenada, un forwarding interno lo inyecta directamente en la lectura. Si un load en la etapa siguiente choca con estas coordenadas, el hardware inyecta un bubble (instrucción NOP) en el latch ID/EX para forzar un stall de un ciclo.

Durante la etapa de **Execute (EX)**, la ALU ejecuta las operaciones matemáticas que le indican las distintas señales de control, ignorando los registros originales si la `Forwarding Unit` decide intervenir. Esta etapa es la encargada de resolver los branches físicos. Cuando restamos los operandos para evaluar algo, por ejemplo un salto condicional, la ALU decide el destino del programa. Si se confirma el salto (pc_src = 1), una señal de *flush* arrasa con las dos instrucciones erróneas que ya venían viajando atrás en las etapas IF e ID, convirtiéndolas en NOPs que no sirven para nada o que indican que esas instrucciones son invalidas.

Cuando la instruccion llega a la **Memory Access (MEM)**, el procesador interactúa con la `Data Memory` usando el cálculo aritmético previo de la ALU como puntero físico. Si la instrucción es un load, la memoria extrae el dato y lo deposita en el latch final MEM/WB. Si es un store, el dato que venía viajando por el pipeline se inyecta en los pines de escritura. Aqui existe  un forwarding exclusivo que hace lo siguiente: si un store necesita escribir un dato que recién fue traído por un load inmediatamente anterior, el dato se intercepta desde el latch final y se inyecta a la memoria en el mismo ciclo, evitando frenar el reloj. Las instrucciones puramente matemáticas simplemente atraviesan esta etapa de forma pasiva.

Por ultimo en el **Write Back (WB)**, un multiplexor decide si el dato definitivo a guardar en los registros proviene de la ALU, de la memoria o si es la dirección de retorno de una subrutina. Este valor se graba sincrónicamente en el `Register File` en el flanco del reloj, cerrando el ciclo de la instrucción. Si una instrucción de detención logra atravesar todo el silicio hasta aquí, se levanta la señal combinacional halt_done, confirmando el drenaje total del pipeline y paralizando el sistema para el volcado del estado.

## Resolución Físico-Lógica de Riesgos (Hazards)


La segmentación introduce el problema temporal donde los datos necesarios todavia no estan disponibles en el banco de registros. Para mantener un CPI (Ciclos Por Instrucción) cercano a 1, el hardware implementa dos mecanismos independientes.

La `Forwarding Unit` opera en la etapa **EX** como un observer combinacional puro que ignora por completo el opcode. Su único trabajo es comparar los cables de 5 bits de las coordenadas fuente (rs1 y rs2) de la instrucción entrante, contra las coordenadas de destino (rd) de las instrucciones más viejas estancadas en los latches EX/MEM y MEM/WB. Si detecta una coincidencia matemática, acciona multiplexores físicos para bloquear el dato obsoleto (viejo) del banco de registros y obtener "al vuelo" el nuevo valor. Otorga prioridad absoluta al latch EX/MEM para asegurar que siempre se inyecte el resultado más reciente en caso de modificaciones sucesivas al mismo registro.

Y cuando el cortocircuito no es suficiente, tiene que intervenir la `Hazard Unit` desde la etapa **ID**. Basicamente, su misión es detectar el riesgo load-use, donde la instrucción en EX es de lectura de memoria y la instrucción en ID necesita ese dato para operar aritméticamente. Cuando confirmamos que la memoria RAM aún no fue leída, esta unidad toma el control del reloj del Program Counter y del latch IF/ID, congelando su estado e inyectando un NOP hacia la etapa EX. Tras este ciclo de stall, el load alcanza la etapa WB, permitiendo que la `Forwarding Unit` rescate el dato justo a tiempo.

## Decisiones Arquitectónicas (explicadas por mi)


El diseño de este datapath prioriza la limpieza del ruteo físico en el silicio por sobre optimizaciones teóricas que requerirían hardware redundante.

### Saltos resueltos en EX

Toda la lógica de control de flujo (branches condicionales y saltos incondicionales) se concentra en la etapa de ejecución. Esto permite reutilizar el hardware físico de la ALU existente para realizar las sumas y restas de evaluación, aprovechando toda la red de la Forwarding Unit que ya alimenta sus entradas. El hecho de resolverlos en la etapa ID ahorraría un ciclo de penalidad, pero exigiría fabricar un comparador dedicado, un sumador de direcciones adicional y una red de forwarding exclusiva para esa etapa temprana, congestionando innecesariamente el diseño. Se asume siempre una predicción estática de "no tomado", asumiendo que el código fluirá secuencialmente hasta que la ALU demuestre lo contrario.

### Bypass interno en el Register File

Para resolver el riesgo estructural donde una instrucción intenta leer un registro en el exacto milisegundo en que otra lo está escribiendo (WB y ID operando simultáneamente), se implementó un comportamiento de escritura prioritaria (write-first) dentro del propio componente. Si la dirección de lectura coincide con la de escritura y la señal de habilitación está activa, un multiplexor combinacional interno devuelve directamente el dato entrante. Esto en teoria deberia aíslar la complejidad, eliminando la necesidad de crear un tercer nivel de forwarding externo. Ademas fisicamente se crean dos puertos exclusivos para lectura asincronica y uno para escritura, por lo que los problemas solo se dan en el momento en que se detecta que se esta intentando leer un registro desactualizado y se aplica el bypass.

Esto se hace para simplificar y evitar la tecnica que vimos en el teorico que decia que habia que escribir en el flanco de bajada y leer en el de subida. 

### Vaciado del pipeline con la instruccion de HALT

La finalizacion de ejecución no opera cortando bruscamente la señal de reloj, sino a través de un opcode dedicado que se inyecta en el flujo. Al decodificarse en ID, bloquea inmediatamente el Program Counter para no introducir código basura, pero permite que las instrucciones útiles que lo preceden sigan avanzando. El HALT viaja pasivamente empujando los datos hasta llegar a WB, garantizando mecánicamente que todas las escrituras en memoria y registros hayan concluido antes de levantar la bandera de detención para el volcado serial.

### DATAPATH

El datapath que implementamos es el mismo que se vio en la teoria que es el siguiente:

![datapath](images/datapath.png)

### Modulo ALU, ALU CONTROL y Control Unit

Ya esta bien explicado pero para un resumen mas facil:

1) La Control Unit es la que "vive" fisicamente en la etapa ID, decodifica que tipo de operacion se tiene que hacer y ademas genera la signal que despues usan los latches posteriores. Como decodifica cada operacion? recibe el opcode y con un switch case directamente sabe el tipo de operacion.
2) El ALU control recibe la salida de la control unit y decide que operacion se tiene que hacer en la alu.
3) La ALU propiamente dicha recibe los parametros y ejecuta realmente la operacion
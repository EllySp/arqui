`timescale 1ns / 1ps
// ============================================================================
// TOP: procesador + debug unit + UART
//
//   PC (Python) <--UART--> DEBUG UNIT <--> PROCESSOR
//
// El clock entra de la placa y va DIRECTO a todos los modulos: en ninguna
// parte se corta ni se multiplexa (consigna). Lo unico que se habilita o no
// es el AVANCE del datapath (clock_enable), que es logica comun, no clock.
// ============================================================================
module top #(
    parameter CLOCK_FREQ = 50000000,
    parameter BAUD_RATE  = 19200
)(
    input        clk,
    input        reset,
    input        uart_rx_pin,
    output       uart_tx_pin,
    output [3:0] leds          // estado basico
);

// ---------------------------- Clocking Wizard ----------------------------
// El oscilador de la placa es fijo a 100 MHz y el pipeline no cierra timing
// a esa frecuencia (WNS = -3.1 ns). El MMCM genera sys_clk a 50 MHz, que es
// el reloj que ve TODA la logica (y coincide con CLOCK_FREQ para la UART).
// sys_reset mantiene todo en reset hasta que el MMCM engancha (locked).
wire sys_clk;
wire locked;
wire sys_reset;

clk_wiz_1 clk_mmcm (
    .clk_in1  (clk),
    .clk_out1 (sys_clk),
    .reset    (reset),
    .locked   (locked)
);

assign sys_reset = reset || !locked;

// ---------------------------- UART ---------------------------------------

/// s_tick - Ticks generados por baud_rate_generator
wire s_tick;
/// brg    - Generador de ticks a frecuencia deseada
baud_rate_generator #(
    .CLOCK_FREQ (CLOCK_FREQ),
    .BAUD_RATE  (BAUD_RATE)
) brg (
    .clk   (sys_clk),
    .reset (sys_reset),
    .tick  (s_tick)
);

/// rx_data - Datos recividos por UART
wire [7:0] rx_data;
/// rx_done - Indica cuando rx_data se puede leer
wire       rx_done;
/// uart_receiver - Receptor UART
uart_rx #(
    .DATA_BITS (8),
    .SB_TICK   (16)
) uart_receiver (
    .clk          (sys_clk),
    .reset        (sys_reset),
    .rx_in        (uart_rx_pin),
    .s_tick       (s_tick),
    .rx_data      (rx_data),
    .rx_done_tick (rx_done)
);

/// tx_data  - Guarda los datos a transmitir por UART
wire [7:0] tx_data;
/// tx_start - Indica cuando iniciar una transmisión
/// tx_done  - Indica cuando una transmisión finalizó
wire       tx_start, tx_done;
/// uart_transmitter - Transmisor UART
uart_tx #(
    .DATA_BITS (8),
    .SB_TICK   (16)
) uart_transmitter (
    .clk          (sys_clk),
    .reset        (sys_reset),
    .d_in         (tx_data),
    .tx_start     (tx_start),
    .s_tick       (s_tick),
    .tx_data      (uart_tx_pin),
    .tx_done_tick (tx_done)
);

// ----------------------- DEBUG UNIT + PROCESSOR --------------------------

/// proc_reset   - Si 1, la CPU debe limpiar su estado (PC=0, Latches vacios)
/// clock_enable - Utilizado para detener el procesamiento luego de un HALT
/// halt_done    - Indica cuando HALT llegó a la etapa de WB
wire        proc_reset, clock_enable, halt_done;
/// imem_we      - "Instruction Memory Write Enable"
///                coordina escrituras en la memoria de instrucciones
wire        imem_we;
/// imem_waddr   - Indica la dirección de la memoria de instrucciones en 
///                la que se desea escribir.
/// imem_wdata   - Datos que se desan escribir en la memoria de instrucciones
wire [31:0] imem_waddr, imem_wdata;
/// dmem_we     - "Data Memory Write Enable" para la limpieza desde debug
/// dmem_waddr  - dirección de palabra de la memoria de datos
/// dmem_wdata  - dato a escribir durante la limpieza
wire        dmem_we;
wire [31:0] dmem_waddr, dmem_wdata;
/// debug_addr   - Dirección de los datos que la debug_unit solicita
/// debug_data   - Datos expuestos a la debug_unit para que sean transmitidos
wire [7:0]  debug_addr;
wire [31:0] debug_data;

debug_unit #(
    .DUMP_WORDS (78),
    .DMEM_WORDS (256)
) du (
    .clk          (sys_clk),
    .reset        (sys_reset),
    .rx_data      (rx_data),
    .rx_done      (rx_done),
    .tx_data      (tx_data),
    .tx_start     (tx_start),
    .tx_done      (tx_done),
    .proc_reset   (proc_reset),
    .clock_enable (clock_enable),
    .halt_done    (halt_done),
    .imem_we      (imem_we),
    .imem_waddr   (imem_waddr),
    .imem_wdata   (imem_wdata),
    .debug_addr   (debug_addr),
    .debug_data   (debug_data),
    .dmem_we      (dmem_we),
    .dmem_waddr   (dmem_waddr),
    .dmem_wdata   (dmem_wdata)
);

processor #(
    .IMEM_DEPTH (256),
    .DMEM_DEPTH (1024)
) core (
    .clk              (sys_clk),
    .reset            (sys_reset || proc_reset),
    .clock_enable     (clock_enable),
    .imem_debug_we    (imem_we),
    .imem_debug_waddr (imem_waddr),
    .imem_debug_wdata (imem_wdata),
    .dmem_debug_we    (dmem_we),
    .dmem_debug_waddr (dmem_waddr),
    .dmem_debug_wdata (dmem_wdata),
    .debug_addr       (debug_addr),
    .debug_data       (debug_data),
    .halt_done        (halt_done)
);

// LEDs de estado (opcional): [0] corriendo, [1] halt alcanzado
assign leds = {2'b00, halt_done, clock_enable};

endmodule

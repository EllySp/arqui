`timescale 1ns / 1ps
// ============================================================================
// TOP: procesador + debug unit + UART
//
//   PC (Python) <--UART--> DEBUG UNIT <--> PROCESSOR
//
// El clock entra de la placa y va DIRECTO a todos los modulos: en ninguna
// parte se corta ni se multiplexa (consigna). Lo unico que se habilita o no
// es el AVANCE del datapath (clock_enable), que es logica comun, no clock.
//
// OJO con CLOCK_FREQ: tiene que coincidir con el clock real de tu placa
// (Basys3 = 100 MHz; si en el TP2 usaron 50 MHz puede ser por Clock Wizard
// o por la placa). Si no coincide, el baudrate queda corrido y no anda nada.
// ============================================================================
module top #(
    parameter CLOCK_FREQ = 50000000,
    parameter BAUD_RATE  = 19200
)(
    input        clk,
    input        reset,        // boton de reset del sistema
    input        uart_rx_pin,
    output       uart_tx_pin,
    output [3:0] leds          // estado basico (opcional pero util)
);

// ---------------------------- UART ---------------------------------------
wire s_tick;
baud_rate_generator #(
    .CLOCK_FREQ (CLOCK_FREQ),
    .BAUD_RATE  (BAUD_RATE)
) brg (
    .clk   (clk),
    .reset (reset),
    .tick  (s_tick)
);

wire [7:0] rx_data;
wire       rx_done;
uart_rx #(
    .DATA_BITS (8),
    .SB_TICK   (16)
) uart_receiver (
    .clk          (clk),
    .reset        (reset),
    .rx_in        (uart_rx_pin),
    .s_tick       (s_tick),
    .rx_data      (rx_data),
    .rx_done_tick (rx_done)
);

wire [7:0] tx_data;
wire       tx_start, tx_done;
uart_tx #(
    .DATA_BITS (8),
    .SB_TICK   (16)
) uart_transmitter (
    .clk          (clk),
    .reset        (reset),
    .d_in         (tx_data),
    .tx_start     (tx_start),
    .s_tick       (s_tick),
    .tx_data      (uart_tx_pin),
    .tx_done_tick (tx_done)
);

// ----------------------- DEBUG UNIT + PROCESSOR --------------------------
wire        proc_reset, clock_enable, halt_done;
wire        imem_we;
wire [31:0] imem_waddr, imem_wdata;
wire [7:0]  debug_addr;
wire [31:0] debug_data;

debug_unit #(
    .DUMP_WORDS (78)
) du (
    .clk          (clk),
    .reset        (reset),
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
    .debug_data   (debug_data)
);

processor #(
    .IMEM_DEPTH (256),
    .DMEM_DEPTH (1024)
) core (
    .clk              (clk),
    .reset            (reset || proc_reset),
    .clock_enable     (clock_enable),
    .imem_debug_we    (imem_we),
    .imem_debug_waddr (imem_waddr),
    .imem_debug_wdata (imem_wdata),
    .debug_addr       (debug_addr),
    .debug_data       (debug_data),
    .halt_done        (halt_done)
);

// LEDs de estado (opcional): [0] corriendo, [1] halt alcanzado
assign leds = {2'b00, halt_done, clock_enable};

endmodule

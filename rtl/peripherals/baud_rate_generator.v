`timescale 1ns / 1ps
// ============================================================================
// Baud Rate Generator - mismo modulo del TP2
// Genera un tick a BAUD_RATE*16 Hz para el sobremuestreo de la UART.
// ============================================================================
module baud_rate_generator
#(
    parameter CLOCK_FREQ=50000000,
    parameter BAUD_RATE=19200
)(
    input clk,
    input reset,
    output reg tick
);
    //  DIVISOR Indica el número de ciclos de clock que debemos contar entre ticks
    // para obtener el BAUD_RATE deseado
    localparam DIVISOR=CLOCK_FREQ/(BAUD_RATE*16)-1;

    reg [$clog2(DIVISOR)-1:0] counter_reg;

    always @(posedge clk) begin
        if (reset) begin
            counter_reg <=0;
            tick <=0;
        end
        else begin
            if (counter_reg==DIVISOR) begin
                counter_reg <=0;
                tick <= 1;
            end
            else begin
                counter_reg <= counter_reg + 1;
                tick <=0;
            end
        end
    end
endmodule

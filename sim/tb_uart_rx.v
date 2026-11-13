`timescale 1ns / 1ps
// ============================================================================
// Testbench del Receptor Uart
// ============================================================================
module tb_uart_rx;

localparam DATA_BITS = 8;
localparam INPUT_BITS = DATA_BITS + 2;
localparam SB_TICK = 16;
localparam CLK_FRQ = 1;

reg clk;
reg reset;
reg rx_in;
reg s_tick;
wire [DATA_BITS-1:0] rx_data;
wire reg rx_done_tick;

initial begin 
    clk = 0;
    forever begin
        #CLK_FRQ clk = ~clk;
    end
end

uart_rx #(
    .DATA_BITS(DATA_BITS), .SB_TICK(SB_TICK)
) dut (
    .clk(clk), .reset(reset), .rx_in(rx_in), .s_tick(s_tick),
    .rx_data(rx_data), .rx_done_tick(rx_done_tick)
);

integer errors = 0;

task tick_up();
begin
    s_tick = 0;
    #CLK_FRQ;
    for (integer i = 0; i < SB_TICK; i=i+1) begin
        s_tick = 1;
        #CLK_FRQ;
        s_tick = 0;
        #CLK_FRQ;
    end
end
endtask

task check(input [INPUT_BITS] inputs, input [DATA_BITS-1:0] expected);
begin
    for (integer i = 0; i < INPUT_BITS; i=i+1) begin
        rx_in = inputs[i];
        tick_up();
    end

    if (rx_data !== expected) begin
        errors = errors + 1;
        $display("ERROR: input=%b -> %b (esperado %b)",
                 inputs, rx_data, expected);
    end
end
endtask

initial begin
    reset = 1;
    #(CLK_FRQ*10);
    reset = 0;
    #(CLK_FRQ*10);
    $display("=== TB Uart Rx ===");

    // Generar un byte de datos (8 bits)
    for (integer i = 0; i < DATA_BITS; i=i+1) begin
        rx_in = 1'b0;
        tick_up();
    end

    // Generar el bit de start
    rx_in = 1'b0;
    tick_up();

    // Generar los 8 bits de datos
    for (integer i = 0; i < DATA_BITS; i=i+1) begin
        rx_in = 1'b1;
        tick_up();
    end

    // Generar el bit de stop
    rx_in = 1'b1;
    tick_up();

    if (errors == 0) $display("UART RX: TODAS LAS PRUEBAS PASARON");
    else             $display("UART RX: %0d ERRORES", errors);
    $finish;
end

endmodule

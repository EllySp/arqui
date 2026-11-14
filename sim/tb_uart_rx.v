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
wire rx_done_tick;
// Used for tests
reg [DATA_BITS-1:0] expected;
integer test_input;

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

task tick_up(input integer ticks);
    integer j;
begin
    for (j = 0; j < ticks; j=j+1) begin
        s_tick = 1;
        #(CLK_FRQ*2);
        s_tick = 0;
        #(CLK_FRQ*2);
    end
end
endtask

task check_done_tick(input expect, input [1024*8-1:0] state);
begin
    if (rx_done_tick !== expect) begin
        errors = errors + 1;
        $display("ERROR: rx_done_tick no vale %b en estado %0s", expect, state);
    end
end
endtask

task check(input [DATA_BITS-1:0] inputs);
    integer i;
begin
    // tick inicial, indicamos que van a entrar datos
    rx_in = 1'b0;

    // Cambio de estado IDLE a START
    #(CLK_FRQ*2)

    // rx_done_tick debería valer 0 en este punto
    check_done_tick(0, "START");

    // Cambiamos a estado DATA
    tick_up(SB_TICK/2);

    // rx_done_tick debería valer 0 en este punto
    check_done_tick(0, "DATA");

    // Enviamos los datos
    for (i = 0; i < DATA_BITS; i=i+1) begin
        rx_in = inputs[i];
        tick_up(SB_TICK);
    end

    // Bit 1 para indicar que terminamos de mandar los datos
    rx_in = 1'b1;

    // En SB_TICK-1, justo antes de cambiar de estado STOP a IDLE se pone en 1 el bit de done
    tick_up(SB_TICK-1);
    
    // El bit se setea cuando s_tick es 1
    s_tick = 1;
    #(CLK_FRQ*2); // Si dejamos pasar solo posedge más se volvería el bit de done a 0

    // rx_done_tick debería valer 1 en este punto
    check_done_tick(1, "STOP");

    // Dejamos pasar algunos ticks más en estado IDLE
    tick_up(SB_TICK);

    // rx_done_tick debería valer 0 en este punto
    check_done_tick(0, "IDLE");

    // Procesamiento de errores
    if (rx_data !== inputs) begin
        errors = errors + 1;
        $display("ERROR: input=%b -> %b (esperado %b)",
                 inputs, rx_data, inputs);
    end
end
endtask

initial begin
    rx_in = 1;
    reset = 1;
    #(CLK_FRQ*10);
    reset = 0;
    #(CLK_FRQ*10);

    $display("=== TB Uart Rx ===");
    for (test_input = 0; test_input <= {DATA_BITS{1'd1}}; test_input=test_input+1) begin
        check(test_input);
    end

    if (errors == 0) $display("UART RX: TODAS LAS PRUEBAS PASARON");
    else             $display("UART RX: %0d ERRORES", errors);
    $finish;
end

endmodule

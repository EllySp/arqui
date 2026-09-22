`timescale 1ns / 1ps
// ============================================================================
// TESTBENCH DEL PROCESADOR COMPLETO (sin UART ni debug unit)
//
// Estrategia: cargar program.hex directamente en la memoria de instrucciones
// (referencia jerarquica), dejar correr con clock_enable=1 y esperar a
// halt_done. Despues se verifican registros y memoria.
//
// Esto prueba: pipeline completo, forwarding, stalls, branches, memoria.
// HACER ESTO ANTES DE SINTETIZAR. Si aca no anda, en la FPGA tampoco.
//
// El programa usado (sim/programa_tb.asm -> program.hex) deja:
//   x1=5  x2=10  x3=15  x4=15  x5=20  x6=1  x7=7  mem[0..3]=15
// ============================================================================
module tb_processor;

reg clk = 0;
reg reset = 1;
reg clock_enable = 0;
wire halt_done;

always #5 clk = ~clk;   // clock de 100 MHz (periodo 10 ns)

processor #(.IMEM_DEPTH(256), .DMEM_DEPTH(1024)) dut (
    .clk              (clk),
    .reset            (reset),
    .clock_enable     (clock_enable),
    .imem_debug_we    (1'b0),
    .imem_debug_waddr (32'd0),
    .imem_debug_wdata (32'd0),
    .debug_addr       (8'd0),
    .debug_data       (),
    .halt_done        (halt_done)
);

integer errors = 0;
integer timeout;

task check_reg(input [4:0] r, input [31:0] expected);
begin
    if (dut.regfile.regs[r] !== expected) begin
        errors = errors + 1;
        $display("ERROR: x%0d = %h (esperado %h)", r, dut.regfile.regs[r], expected);
    end
end
endtask

initial begin
    // ---- cargar el programa en la memoria de instrucciones ----
    $readmemh("program.hex", dut.imem.mem);

    // ---- reset ----
    repeat (4) @(posedge clk);
    reset = 0;
    @(posedge clk);

    // ---- correr ----
    clock_enable = 1;

    // esperar halt con timeout de seguridad
    timeout = 0;
    while (!halt_done && timeout < 1000) begin
        @(posedge clk);
        timeout = timeout + 1;
    end

    if (timeout >= 1000) begin
        $display("ERROR: TIMEOUT - nunca llego halt_done (falta halt? loop?)");
        $finish;
    end

    clock_enable = 0;
    $display("halt_done alcanzado en ~%0d ciclos", timeout);

    // ---- verificaciones ----
    check_reg(0, 32'd0);
    check_reg(1, 32'd5);
    check_reg(2, 32'd10);
    check_reg(3, 32'd15);
    check_reg(4, 32'd15);     // load con stall
    check_reg(5, 32'd20);     // load-use
    check_reg(6, 32'd1);      // beq NO tomado, esta instruccion corre
    check_reg(7, 32'd7);

    // mem[0..3] = 15 (little-endian)
    if ({dut.dmem.mem[3], dut.dmem.mem[2], dut.dmem.mem[1], dut.dmem.mem[0]} !== 32'd15) begin
        errors = errors + 1;
        $display("ERROR: mem[0] = %h (esperado 15)",
                 {dut.dmem.mem[3], dut.dmem.mem[2], dut.dmem.mem[1], dut.dmem.mem[0]});
    end

    if (errors == 0) $display("PROCESADOR: TODAS LAS PRUEBAS PASARON");
    else             $display("PROCESADOR: %0d ERRORES", errors);
    $finish;
end

// volcado de ondas para GTKWave / Vivado
initial begin
    $dumpfile("tb_processor.vcd");
    $dumpvars(0, tb_processor);
end

endmodule

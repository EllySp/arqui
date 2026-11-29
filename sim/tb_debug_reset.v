`timescale 1ns / 1ps
// ============================================================================
// Testbench del reset/limpieza de la debug unit.
// Verifica que el comando 'R':
//   - active proc_reset durante la limpieza
//   - escriba cero en todas las palabras de la memoria de datos
//   - mantenga clock_enable en 0 mientras limpia
// ============================================================================
module tb_debug_reset;

localparam DMEM_WORDS = 16;

reg clk = 0;
always #5 clk = ~clk;

reg        reset = 1;
reg  [7:0] rx_data = 0;
reg        rx_done = 0;
wire [7:0] tx_data;
wire       tx_start;
reg        tx_done = 1;

wire        proc_reset, clock_enable;
wire        imem_we;
wire [31:0] imem_waddr, imem_wdata;
wire [7:0]  debug_addr;
wire [31:0] debug_data = 32'd0;
wire        dmem_we;
wire [31:0] dmem_waddr, dmem_wdata;

integer errors = 0;
integer i;
integer clear_cycles = 0;
integer reset_cycles = 0;
integer expected_addr = 0;

debug_unit #(
    .DUMP_WORDS (80),
    .DMEM_WORDS (DMEM_WORDS)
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
    .halt_done    (1'b0),
    .imem_we      (imem_we),
    .imem_waddr   (imem_waddr),
    .imem_wdata   (imem_wdata),
    .debug_addr   (debug_addr),
    .debug_data   (debug_data),
    .dmem_we      (dmem_we),
    .dmem_waddr   (dmem_waddr),
    .dmem_wdata   (dmem_wdata)
);

data_memory #(.DEPTH_BYTES(DMEM_WORDS * 4)) dmem (
    .clk          (clk),
    .clock_enable (clock_enable),
    .addr         (32'd0),
    .wdata        (32'd0),
    .mem_read     (1'b0),
    .mem_write    (1'b0),
    .funct3       (3'd2),
    .rdata        (),
    .debug_addr   (32'd0),
    .debug_rdata  (),
    .debug_we     (dmem_we),
    .debug_waddr  (dmem_waddr),
    .debug_wdata  (dmem_wdata)
);

always @(posedge clk) begin
    if (dmem_we) begin
        if (dmem_waddr !== expected_addr) begin
            errors = errors + 1;
            $display("ERROR: clear addr = %0d (esperado %0d)",
                     dmem_waddr, expected_addr);
        end
        if (dmem_wdata !== 32'd0) begin
            errors = errors + 1;
            $display("ERROR: clear data = %h (esperado 0)", dmem_wdata);
        end
        if (clock_enable !== 1'b0) begin
            errors = errors + 1;
            $display("ERROR: clock_enable activo durante clear");
        end
        expected_addr = expected_addr + 1;
        clear_cycles = clear_cycles + 1;
    end
    if (proc_reset)
        reset_cycles = reset_cycles + 1;
end

initial begin
    for (i = 0; i < DMEM_WORDS; i = i + 1)
        dmem.mem[i] = 32'hFFFFFFFF;

    repeat (4) @(negedge clk);
    reset = 0;
    @(negedge clk);

    clear_cycles = 0;
    reset_cycles = 0;
    expected_addr = 0;

    // comando RESET ('R')
    rx_data = 8'h52;
    rx_done = 1;
    @(negedge clk);
    rx_done = 0;

    repeat (DMEM_WORDS + 6) @(posedge clk);

    if (clear_cycles !== DMEM_WORDS) begin
        errors = errors + 1;
        $display("ERROR: clear_cycles = %0d (esperado %0d)",
                 clear_cycles, DMEM_WORDS);
    end
    if (reset_cycles < DMEM_WORDS) begin
        errors = errors + 1;
        $display("ERROR: proc_reset activo %0d ciclos (esperado >= %0d)",
                 reset_cycles, DMEM_WORDS);
    end
    for (i = 0; i < DMEM_WORDS; i = i + 1) begin
        if (dmem.mem[i] !== 32'd0) begin
            errors = errors + 1;
            $display("ERROR: dmem[%0d] = %h (esperado 0)", i, dmem.mem[i]);
        end
    end
    if (du.state !== 4'd0) begin
        errors = errors + 1;
        $display("ERROR: state = %0d (esperado IDLE)", du.state);
    end

    if (errors == 0) $display("RESET DEBUG: TODAS LAS PRUEBAS PASARON");
    else             $display("RESET DEBUG: %0d ERRORES", errors);
    $finish;
end

initial begin
    $dumpfile("tb_debug_reset.vcd");
    $dumpvars(0, tb_debug_reset);
end

endmodule

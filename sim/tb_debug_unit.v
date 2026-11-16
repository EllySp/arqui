`timescale 1ns / 1ps
module tb_debug_unit;

localparam DMEM_WORDS = 16;
localparam IMEM_WORDS = 16;
localparam DUMP_WORDS = 78;
localparam DUMP_BYTES = DUMP_WORDS * 4;
localparam [3:0] ST_IDLE = 4'd0;

reg clk = 0;
always #5 clk = ~clk;

reg        reset = 1;
reg  [7:0] rx_data = 0;
reg        rx_done = 0;
wire [7:0] tx_data;
wire       tx_start;
reg        tx_done = 1;
reg        halt_done = 0;

wire        proc_reset;
wire        clock_enable;
wire        imem_we;
wire [31:0] imem_waddr;
wire [31:0] imem_wdata;
wire [7:0]  debug_addr;
wire [31:0] debug_data;
wire        dmem_we;
wire [31:0] dmem_waddr;
wire [31:0] dmem_wdata;
wire [31:0] imem_instr;
wire [31:0] dmem_rdata;
wire [31:0] dmem_debug_rdata;

integer errors = 0;
integer clock_pulses = 0;
integer reset_pulses = 0;
integer tx_starts = 0;
integer i;

reg [7:0]  dump [0:DUMP_BYTES-1];
reg [31:0] prog [0:3];

assign debug_data = 32'hA5A50000 | debug_addr;

always @(posedge clk) begin
    if (clock_enable)
        clock_pulses = clock_pulses + 1;
    if (proc_reset)
        reset_pulses = reset_pulses + 1;
    if (tx_start)
        tx_starts = tx_starts + 1;
end

debug_unit #(
    .DUMP_WORDS (DUMP_WORDS),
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

instruction_memory #(.DEPTH_WORDS(IMEM_WORDS)) imem (
    .clk         (clk),
    .pc          (32'd0),
    .instr       (imem_instr),
    .debug_we    (imem_we),
    .debug_waddr (imem_waddr),
    .debug_wdata (imem_wdata)
);

data_memory #(.DEPTH_BYTES(DMEM_WORDS * 4)) dmem (
    .clk          (clk),
    .clock_enable (clock_enable),
    .addr         (32'd0),
    .wdata        (32'd0),
    .mem_read     (1'b0),
    .mem_write    (1'b0),
    .funct3       (3'd2),
    .rdata        (dmem_rdata),
    .debug_addr   (32'd0),
    .debug_rdata  (dmem_debug_rdata),
    .debug_we     (dmem_we),
    .debug_waddr  (dmem_waddr),
    .debug_wdata  (dmem_wdata)
);

task send_byte(input [7:0] value);
begin
    @(negedge clk);
    rx_data = value;
    rx_done = 1;
    @(negedge clk);
    rx_done = 0;
end
endtask

task send_word(input [31:0] value);
integer k;
begin
    for (k = 0; k < 4; k = k + 1)
        send_byte((value >> (8 * k)) & 8'hFF);
end
endtask

task wait_idle;
begin
    while (du.state == ST_IDLE) @(posedge clk);
    while (du.state != ST_IDLE) @(posedge clk);
    repeat (2) @(posedge clk);
end
endtask

task recv_dump;
integer k;
begin
    for (k = 0; k < DUMP_BYTES; k = k + 1) begin
        @(posedge clk);
        while (!tx_start) @(posedge clk);
        dump[k] = tx_data;
    end
    while (du.state != ST_IDLE) @(posedge clk);
    @(posedge clk);
end
endtask

task check_dump;
integer k;
integer b;
reg [31:0] expected_word;
begin
    for (k = 0; k < DUMP_WORDS; k = k + 1) begin
        expected_word = 32'hA5A50000 + k;
        for (b = 0; b < 4; b = b + 1) begin
            if (dump[k * 4 + b] !== expected_word[8 * b +: 8]) begin
                errors = errors + 1;
                $display("ERROR: dump[%0d][%0d] = %02h (esperado %02h)",
                         k, b, dump[k * 4 + b], expected_word[8 * b +: 8]);
            end
        end
    end
end
endtask

task check_imem;
integer k;
begin
    for (k = 0; k < 4; k = k + 1) begin
        if (imem.mem[k] !== prog[k]) begin
            errors = errors + 1;
            $display("ERROR: imem[%0d] = %08h (esperado %08h)",
                     k, imem.mem[k], prog[k]);
        end
    end
end
endtask

task check_dmem_zero;
integer k;
begin
    for (k = 0; k < DMEM_WORDS; k = k + 1) begin
        if (dmem.mem[k] !== 32'd0) begin
            errors = errors + 1;
            $display("ERROR: dmem[%0d] = %08h (esperado 0)", k, dmem.mem[k]);
        end
    end
end
endtask

task check_no_tx(input [255:0] test_name);
begin
    if (tx_starts != 0) begin
        errors = errors + 1;
        $display("ERROR: %0s envio %0d bytes de dump", test_name, tx_starts);
    end
end
endtask

initial begin
    prog[0] = 32'h00500093;
    prog[1] = 32'h00a00113;
    prog[2] = 32'h002081b3;
    prog[3] = 32'h00000073;

    for (i = 0; i < DMEM_WORDS; i = i + 1)
        dmem.mem[i] = 32'hFFFFFFFF;
    for (i = 0; i < IMEM_WORDS; i = i + 1)
        imem.mem[i] = 32'hDEADBEEF;

    repeat (4) @(negedge clk);
    reset = 0;
    @(negedge clk);

    clock_pulses = 0;
    reset_pulses = 0;
    tx_starts = 0;
    send_byte(8'h4C);
    send_word(4);
    for (i = 0; i < 4; i = i + 1)
        send_word(prog[i]);
    wait_idle;

    check_imem;
    check_dmem_zero;
    check_no_tx("load");
    if (clock_pulses != 0) begin
        errors = errors + 1;
        $display("ERROR: clock_enable activo durante load (%0d ciclos)",
                 clock_pulses);
    end
    if (reset_pulses < DMEM_WORDS) begin
        errors = errors + 1;
        $display("ERROR: proc_reset activo %0d ciclos (esperado >= %0d)",
                 reset_pulses, DMEM_WORDS);
    end

    clock_pulses = 0;
    tx_starts = 0;
    send_byte(8'h44);
    recv_dump;
    check_dump;
    if (tx_starts != DUMP_BYTES) begin
        errors = errors + 1;
        $display("ERROR: dump envio %0d bytes (esperado %0d)",
                 tx_starts, DUMP_BYTES);
    end
    if (clock_pulses != 0) begin
        errors = errors + 1;
        $display("ERROR: clock_enable activo durante dump (%0d ciclos)",
                 clock_pulses);
    end

    clock_pulses = 0;
    tx_starts = 0;
    send_byte(8'h53);
    recv_dump;
    check_dump;
    if (clock_pulses != 1) begin
        errors = errors + 1;
        $display("ERROR: step genero %0d ciclos (esperado 1)", clock_pulses);
    end
    if (tx_starts != DUMP_BYTES) begin
        errors = errors + 1;
        $display("ERROR: step envio %0d bytes (esperado %0d)",
                 tx_starts, DUMP_BYTES);
    end

    halt_done = 1;
    clock_pulses = 0;
    tx_starts = 0;
    send_byte(8'h53);
    recv_dump;
    check_dump;
    if (clock_pulses != 0) begin
        errors = errors + 1;
        $display("ERROR: step en HALT genero %0d ciclos", clock_pulses);
    end
    if (tx_starts != DUMP_BYTES) begin
        errors = errors + 1;
        $display("ERROR: step en HALT envio %0d bytes (esperado %0d)",
                 tx_starts, DUMP_BYTES);
    end
    halt_done = 0;

    for (i = 0; i < DMEM_WORDS; i = i + 1)
        dmem.mem[i] = 32'hFFFFFFFF;
    clock_pulses = 0;
    tx_starts = 0;
    send_byte(8'h43);
    wait (clock_enable == 1'b1);
    repeat (3) @(posedge clk);
    halt_done = 1;
    recv_dump;
    check_dump;
    check_dmem_zero;
    if (tx_starts != DUMP_BYTES) begin
        errors = errors + 1;
        $display("ERROR: run envio %0d bytes (esperado %0d)",
                 tx_starts, DUMP_BYTES);
    end
    if (clock_pulses < 3) begin
        errors = errors + 1;
        $display("ERROR: run genero solo %0d ciclos", clock_pulses);
    end
    halt_done = 0;

    for (i = 0; i < DMEM_WORDS; i = i + 1)
        dmem.mem[i] = 32'hFFFFFFFF;
    clock_pulses = 0;
    reset_pulses = 0;
    tx_starts = 0;
    send_byte(8'h52);
    wait_idle;
    check_dmem_zero;
    check_no_tx("reset");
    if (clock_pulses != 0) begin
        errors = errors + 1;
        $display("ERROR: reset genero %0d ciclos de clock", clock_pulses);
    end
    if (reset_pulses < DMEM_WORDS) begin
        errors = errors + 1;
        $display("ERROR: reset mantuvo proc_reset %0d ciclos (esperado >= %0d)",
                 reset_pulses, DMEM_WORDS);
    end

    if (errors == 0) $display("DEBUG UNIT: TODAS LAS PRUEBAS PASARON");
    else             $display("DEBUG UNIT: %0d ERRORES", errors);
    $finish;
end

initial begin
    #2000000;
    $display("DEBUG UNIT: TIMEOUT");
    $finish;
end

initial begin
    $dumpfile("tb_debug_unit.vcd");
    $dumpvars(0, tb_debug_unit);
end

endmodule

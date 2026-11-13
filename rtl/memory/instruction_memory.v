`timescale 1ns / 1ps
// ============================================================================
// Memoria de instrucciones (program memory)
// - Lectura ASINCRONICA usando el PC (el procesador la lee en IF)
// - Escritura SINCRONA desde la DEBUG UNIT (carga del programa por UART)
//
// Se indexa por palabra: PC es direccion de byte, se usa pc[MSB:2].
// Para simulacion se puede precargar con $readmemh (ver sim/tb_processor.v).
// ============================================================================
module instruction_memory #(
    parameter DEPTH_WORDS = 256                     // 256 x 4 bytes = 1 KB
)(
    input              clk,
    // Puerto del procesador (solo lectura)
    input      [31:0]  pc,
    output     [31:0]  instr,
    // Puerto de la debug unit (solo escritura)
    input              debug_we,
    input      [31:0]  debug_waddr,                 // direccion de PALABRA
    input      [31:0]  debug_wdata
);

localparam AW = $clog2(DEPTH_WORDS);                // bits de direccion de palabra

(* ram_style = "distributed" *) reg [31:0] mem [0:DEPTH_WORDS-1];

// Precarga opcional para simulacion (comentar en el bitstream final)
// initial $readmemh("program.hex", mem);

// Descarta los 2 LSB de pc para asegurar que la lectura se alinee a palabras de 4 bytes
assign instr = mem[pc[AW+1:2]];

always @(posedge clk) begin
    if (debug_we)
        mem[debug_waddr[AW-1:0]] <= debug_wdata;
end

endmodule

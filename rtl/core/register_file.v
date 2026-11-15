`timescale 1ns / 1ps
// ============================================================================
// Banco de registros: 32 registros de 32 bits.
// - x0 esta cableado a 0 (nunca se escribe, leerlo da 0)
// - 2 puertos de lectura asincronica (rs1, rs2) para el datapath
// - 1 puerto de escritura sincrona (desde WB)
// - 1 puerto extra de lectura asincronica para la DEBUG UNIT
//
// DETALLE CLAVE: la lectura tiene "bypass" de la escritura. Si WB esta
// escribiendo x5 en este mismo ciclo y ID quiere leer x5, le devolvemos
// directamente el dato que se esta escribiendo. Esto evita un riesgo de
// datos entre una instruccion en WB y otra en ID (distancia 3), sin tener
// que escribir en el flanco negativo del clock.
// ============================================================================
module register_file (
    input             clk,
    input             reset,       // limpia todos los registros
    input             we,          // write enable (ya viene AND clock_enable)
    input      [4:0]  waddr,       // rd (desde MEM/WB)
    input      [31:0] wdata,       // dato a escribir
    input      [4:0]  raddr1,      // rs1
    input      [4:0]  raddr2,      // rs2
    input      [4:0]  debug_addr,  // puerto de la debug unit
    output     [31:0] rdata1,
    output     [31:0] rdata2,
    output     [31:0] debug_data
);

reg [31:0] regs [0:31];

// Inicializacion para simulacion y configuracion de la FPGA.
integer i;
initial begin
    for (i = 0; i < 32; i = i + 1)
        regs[i] = 32'd0;
end

// Escritura sincrona. x0 jamas se escribe.
always @(posedge clk) begin
    if (reset) begin
        for (i = 0; i < 32; i = i + 1)
            regs[i] <= 32'd0;
    end else if (we && (waddr != 5'd0))
        regs[waddr] <= wdata;
end

// Lecturas asincronicas con bypass de escritura
assign rdata1 = (raddr1 == 5'd0)              ? 32'd0 :
                (we && (waddr == raddr1))     ? wdata : regs[raddr1];

assign rdata2 = (raddr2 == 5'd0)              ? 32'd0 :
                (we && (waddr == raddr2))     ? wdata : regs[raddr2];

// Puerto de debug: lectura directa (no necesita bypass, se lee con el
// procesador frenado)
assign debug_data = (debug_addr == 5'd0) ? 32'd0 : regs[debug_addr];

endmodule

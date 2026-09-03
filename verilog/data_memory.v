`timescale 1ns / 1ps
// ============================================================================
// Memoria de datos, BYTE-addressable y little-endian.
// - Escritura sincrona: sb / sh / sw segun funct3
// - Lectura asincronica: lb / lh / lw / lbu / lhu segun funct3
// - Puerto extra de lectura (por palabra alineada) para la DEBUG UNIT
//
// Las direcciones se enmascaran al tamano de la memoria (wrap-around): si un
// programa bugueado accede fuera de rango, no hay X en simulacion.
//
// La escritura esta ANDEADA con clock_enable: con el procesador frenado
// la memoria no cambia.
// ============================================================================
module data_memory #(
    parameter DEPTH_BYTES = 1024                    // 1 KB
)(
    input              clk,
    input              clock_enable,
    // Puerto del procesador
    input      [31:0]  addr,                        // direccion de BYTE
    input      [31:0]  wdata,
    input              mem_read,                    // (informativa)
    input              mem_write,
    input      [2:0]   funct3,                      // ancho y signo
    output reg [31:0]  rdata,
    // Puerto de la debug unit (lectura de palabra alineada)
    input      [31:0]  debug_addr,                  // direccion de BYTE (mult. de 4)
    output     [31:0]  debug_rdata
);

localparam AW = $clog2(DEPTH_BYTES);                // bits de direccion de byte

reg [7:0] mem [0:DEPTH_BYTES-1];

localparam F3_BYTE  = 3'b000;   // lb / sb
localparam F3_HALF  = 3'b001;   // lh / sh
localparam F3_WORD  = 3'b010;   // lw / sw
localparam F3_BYTEU = 3'b100;   // lbu
localparam F3_HALFU = 3'b101;   // lhu

// direcciones de cada byte de la palabra (con wrap natural por el ancho)
wire [AW-1:0] a0 = addr[AW-1:0];
wire [AW-1:0] a1 = a0 + 1;
wire [AW-1:0] a2 = a0 + 2;
wire [AW-1:0] a3 = a0 + 3;

wire [AW-1:0] d0 = debug_addr[AW-1:0];
wire [AW-1:0] d1 = d0 + 1;
wire [AW-1:0] d2 = d0 + 2;
wire [AW-1:0] d3 = d0 + 3;

// ------------------------- escritura sincrona ------------------------------
always @(posedge clk) begin
    if (mem_write && clock_enable) begin
        case (funct3)
            F3_BYTE: begin
                mem[a0] <= wdata[7:0];
            end
            F3_HALF: begin
                mem[a0] <= wdata[7:0];
                mem[a1] <= wdata[15:8];
            end
            F3_WORD: begin
                mem[a0] <= wdata[7:0];
                mem[a1] <= wdata[15:8];
                mem[a2] <= wdata[23:16];
                mem[a3] <= wdata[31:24];
            end
            default: ; // no escribe
        endcase
    end
end

// ------------------------- lectura asincronica -----------------------------
// little-endian: el byte menos significativo esta en la direccion mas baja
always @(*) begin
    case (funct3)
        F3_BYTE:  rdata = {{24{mem[a0][7]}}, mem[a0]};                 // lb
        F3_HALF:  rdata = {{16{mem[a1][7]}}, mem[a1], mem[a0]};        // lh
        F3_WORD:  rdata = {mem[a3], mem[a2], mem[a1], mem[a0]};        // lw
        F3_BYTEU: rdata = {24'd0, mem[a0]};                            // lbu
        F3_HALFU: rdata = {16'd0, mem[a1], mem[a0]};                   // lhu
        default:  rdata = {mem[a3], mem[a2], mem[a1], mem[a0]};        // lw
    endcase
end

// ------------------------- puerto de debug ---------------------------------
assign debug_rdata = {mem[d3], mem[d2], mem[d1], mem[d0]};

endmodule

`timescale 1ns / 1ps
// ============================================================================
// Memoria de datos, BYTE-addressable y little-endian, organizada por PALABRA.
//
// - Un solo puerto de lectura asincronica, compartido en el tiempo entre el
//   procesador (etapa MEM, cuando clock_enable = 1) y la Debug Unit (dump,
//   con el procesador frenado). Como nunca acceden a la vez, no hay hazard
//   estructural y no hace falta un segundo puerto fisico.
// - Escritura sincrona con mascara de bytes derivada de funct3:
//     sb -> 1 carril (cualquier direccion),
//     sh -> 2 carriles (requiere addr[0] == 0),
//     sw -> 4 carriles (requiere addr[1:0] == 0).

// - La lectura arma una ventana de 2 palabras adyacentes, asi los loads
//   (incluso desalineados) devuelven exactamente los mismos bytes que antes,
//   con wrap-around natural al final de la memoria.

// (* ram_style = "distributed" *) es una directiva del compilador que le
// dice al hardware que implemente el arreglo usando RAM distribuida,
// Esto se conoce como LUTRAM (Look Up Table RAM)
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
    output     [31:0]  debug_rdata,
    // Puerto de la debug unit (escritura para limpieza)
    input              debug_we,
    input      [31:0]  debug_waddr,                 // direccion de PALABRA
    input      [31:0]  debug_wdata
);

localparam WORDS = DEPTH_BYTES / 4;               // 256 palabras
localparam WW    = $clog2(WORDS);                 // bits de indice de palabra

(* ram_style = "distributed" *) reg [31:0] mem [0:WORDS-1];

localparam F3_BYTE  = 3'b000;   // lb / sb
localparam F3_HALF  = 3'b001;   // lh / sh
localparam F3_WORD  = 3'b010;   // lw / sw
localparam F3_BYTEU = 3'b100;   // lbu
localparam F3_HALFU = 3'b101;   // lhu

// ------------------------- puerto de lectura compartido --------------------
// Cuando esta en Runtime lo usa el procesador
// Cuando se frena lo usa la Debug Unit

wire [31:0]   raddr = clock_enable ? addr : debug_addr;
wire [WW-1:0] ridx  = raddr[WW+1:2];
wire [WW-1:0] ridx1 = ridx + {{(WW-1){1'b0}}, 1'b1};   // palabra siguiente (wrap)
wire [1:0]    roff  = raddr[1:0];

wire [31:0] word0 = mem[ridx];
wire [31:0] word1 = mem[ridx1];

// Ventana de 8 bytes: el byte i del resultado es el byte (raddr+i) de la memoria. 
wire [63:0] window = {word1, word0};
wire [31:0] sel    = window >> {roff, 3'b000};

// ------------------------- lectura del procesador --------------------------
// little-endian: el byte menos significativo esta en la direccion mas baja
always @(*) begin
    case (funct3)
        F3_BYTE:  rdata = {{24{sel[7]}}, sel[7:0]};             // lb
        F3_HALF:  rdata = {{16{sel[15]}}, sel[15:0]};           // lh
        F3_WORD:  rdata = sel;                                  // lw
        F3_BYTEU: rdata = {24'd0, sel[7:0]};                    // lbu
        F3_HALFU: rdata = {16'd0, sel[15:0]};                   // lhu
        default:  rdata = sel;                                  // lw
    endcase
end

// ------------------------- lectura de debug --------------------------------
// debug_addr siempre viene alineada: la palabra pedida es word0.
assign debug_rdata = word0;

// ------------------------- escritura con mascara de bytes ------------------
wire [1:0]    woff          = addr[1:0];
wire [WW-1:0] widx          = addr[WW+1:2];
wire [31:0]   wdata_aligned = wdata << {woff, 3'b000};
wire [3:0]    lane_en = (funct3 == F3_WORD) ? ((woff == 2'b00)   ? 4'b1111 : 4'b0000) :
                        (funct3 == F3_HALF) ? ((woff[0] == 1'b0) ? (4'b0011 << woff) : 4'b0000) :
                        (funct3 == F3_BYTE) ? (4'b0001 << woff) : 4'b0000;

// La escritura del procesador esta vinculada con clock_enable: con la CPU
// frenada, solo el puerto de debug puede modificar la memoria.
always @(posedge clk) begin
    if (debug_we) begin
        mem[debug_waddr[WW-1:0]] <= debug_wdata;
    end else if (mem_write && clock_enable) begin
        if (lane_en[0]) mem[widx][7:0]   <= wdata_aligned[7:0];
        if (lane_en[1]) mem[widx][15:8]  <= wdata_aligned[15:8];
        if (lane_en[2]) mem[widx][23:16] <= wdata_aligned[23:16];
        if (lane_en[3]) mem[widx][31:24] <= wdata_aligned[31:24];
    end
end

endmodule

`timescale 1ns / 1ps
// ============================================================================
// Latch IF/ID: separa la etapa de busqueda de la de decodificacion.
// - enable: cuando esta en 0, retiene el valor (stall por load-use)
// - flush:  carga un NOP (salto tomado o drenado por HALT)
// El reset tambien carga un NOP: el pipeline arranca "vacio".
// ============================================================================
module if_id (
    input             clk,
    input             reset,
    input             enable,
    input             flush,
    input      [31:0] pc_in,
    input      [31:0] pc_plus4_in,
    input      [31:0] instr_in,
    output reg [31:0] pc_out,
    output reg [31:0] pc_plus4_out,
    output reg [31:0] instr_out
);

localparam NOP = 32'h00000013;   // addi x0, x0, 0

always @(posedge clk) begin
    if (reset) begin
        pc_out       <= 32'd0;
        pc_plus4_out <= 32'd0;
        instr_out    <= NOP;
    end else if (enable) begin
        if (flush) begin
            pc_out       <= 32'd0;
            pc_plus4_out <= 32'd0;
            instr_out    <= NOP;
        end else begin
            pc_out       <= pc_in;
            pc_plus4_out <= pc_plus4_in;
            instr_out    <= instr_in;
        end
    end
end

endmodule

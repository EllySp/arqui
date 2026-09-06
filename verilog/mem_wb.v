`timescale 1ns / 1ps
// ============================================================================
// Latch MEM/WB: lo ultimo antes de escribir el banco de registros.
// La senal halt llega aca y ahi recien se considera "terminado" el programa:
// cuando halt esta en WB, el resto del pipeline ya son burbujas -> pipeline
// vacio, tal como pide la consigna.
// ============================================================================
module mem_wb (
    input             clk,
    input             reset,
    input             enable,
    // datos
    input      [31:0] alu_result_in,
    input      [31:0] mem_data_in,
    input      [31:0] pc_plus4_in,
    input      [4:0]  rd_in,
    // control
    input             reg_write_in,
    input      [1:0]  mem_to_reg_in,
    input             halt_in,
    // salidas
    output reg [31:0] alu_result_out,
    output reg [31:0] mem_data_out,
    output reg [31:0] pc_plus4_out,
    output reg [4:0]  rd_out,
    output reg        reg_write_out,
    output reg [1:0]  mem_to_reg_out,
    output reg        halt_out
);

always @(posedge clk) begin
    if (reset) begin
        alu_result_out <= 32'd0;
        mem_data_out   <= 32'd0;
        pc_plus4_out   <= 32'd0;
        rd_out         <= 5'd0;
        reg_write_out  <= 1'b0;
        mem_to_reg_out <= 2'd0;
        halt_out       <= 1'b0;
    end else if (enable) begin
        alu_result_out <= alu_result_in;
        mem_data_out   <= mem_data_in;
        pc_plus4_out   <= pc_plus4_in;
        rd_out         <= rd_in;
        reg_write_out  <= reg_write_in;
        mem_to_reg_out <= mem_to_reg_in;
        halt_out       <= halt_in;
    end
end

endmodule

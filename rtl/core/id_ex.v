`timescale 1ns / 1ps
// ============================================================================
// Latch ID/EX: el mas cargado de senales. Lleva datos + control.
// - flush mete una burbuja: TODAS las senales de control en 0
//   (equivale a un NOP: no escribe registros ni memoria, no salta)
// ============================================================================
module id_ex (
    input             clk,
    input             reset,
    input             enable,
    input             flush,
    // datos
    input      [31:0] pc_in,
    input      [31:0] pc_plus4_in,
    input      [31:0] rs1_data_in,
    input      [31:0] rs2_data_in,
    input      [31:0] imm_in,
    input      [4:0]  rs1_in,
    input      [4:0]  rs2_in,
    input      [4:0]  rd_in,
    input      [2:0]  funct3_in,
    input             funct7_5_in,
    // control
    input      [2:0]  alu_op_in,
    input             alu_src_in,
    input             mem_read_in,
    input             mem_write_in,
    input             reg_write_in,
    input      [1:0]  mem_to_reg_in,
    input             branch_in,
    input             jump_in,
    input             is_jalr_in,
    input             halt_in,
    // salidas: datos
    output reg [31:0] pc_out,
    output reg [31:0] pc_plus4_out,
    output reg [31:0] rs1_data_out,
    output reg [31:0] rs2_data_out,
    output reg [31:0] imm_out,
    output reg [4:0]  rs1_out,
    output reg [4:0]  rs2_out,
    output reg [4:0]  rd_out,
    output reg [2:0]  funct3_out,
    output reg        funct7_5_out,
    // salidas: control
    output reg [2:0]  alu_op_out,
    output reg        alu_src_out,
    output reg        mem_read_out,
    output reg        mem_write_out,
    output reg        reg_write_out,
    output reg [1:0]  mem_to_reg_out,
    output reg        branch_out,
    output reg        jump_out,
    output reg        is_jalr_out,
    output reg        halt_out
);

always @(posedge clk) begin
    if (reset) begin
        pc_out         <= 32'd0;
        pc_plus4_out   <= 32'd0;
        rs1_data_out   <= 32'd0;
        rs2_data_out   <= 32'd0;
        imm_out        <= 32'd0;
        rs1_out        <= 5'd0;
        rs2_out        <= 5'd0;
        rd_out         <= 5'd0;
        funct3_out     <= 3'd0;
        funct7_5_out   <= 1'b0;
        alu_op_out     <= 3'd0;
        alu_src_out    <= 1'b0;
        mem_read_out   <= 1'b0;
        mem_write_out  <= 1'b0;
        reg_write_out  <= 1'b0;
        mem_to_reg_out <= 2'd0;
        branch_out     <= 1'b0;
        jump_out       <= 1'b0;
        is_jalr_out    <= 1'b0;
        halt_out       <= 1'b0;
    end else if (enable) begin
        if (flush) begin
            // burbuja: solo importa que el control quede en 0
            pc_out         <= 32'd0;
            pc_plus4_out   <= 32'd0;
            rs1_data_out   <= 32'd0;
            rs2_data_out   <= 32'd0;
            imm_out        <= 32'd0;
            rs1_out        <= 5'd0;
            rs2_out        <= 5'd0;
            rd_out         <= 5'd0;
            funct3_out     <= 3'd0;
            funct7_5_out   <= 1'b0;
            alu_op_out     <= 3'd0;
            alu_src_out    <= 1'b0;
            mem_read_out   <= 1'b0;
            mem_write_out  <= 1'b0;
            reg_write_out  <= 1'b0;
            mem_to_reg_out <= 2'd0;
            branch_out     <= 1'b0;
            jump_out       <= 1'b0;
            is_jalr_out    <= 1'b0;
            halt_out       <= 1'b0;
        end else begin
            pc_out         <= pc_in;
            pc_plus4_out   <= pc_plus4_in;
            rs1_data_out   <= rs1_data_in;
            rs2_data_out   <= rs2_data_in;
            imm_out        <= imm_in;
            rs1_out        <= rs1_in;
            rs2_out        <= rs2_in;
            rd_out         <= rd_in;
            funct3_out     <= funct3_in;
            funct7_5_out   <= funct7_5_in;
            alu_op_out     <= alu_op_in;
            alu_src_out    <= alu_src_in;
            mem_read_out   <= mem_read_in;
            mem_write_out  <= mem_write_in;
            reg_write_out  <= reg_write_in;
            mem_to_reg_out <= mem_to_reg_in;
            branch_out     <= branch_in;
            jump_out       <= jump_in;
            is_jalr_out    <= is_jalr_in;
            halt_out       <= halt_in;
        end
    end
end

endmodule

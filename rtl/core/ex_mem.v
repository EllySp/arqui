`timescale 1ns / 1ps

module ex_mem (
    input             clk,
    input             reset,
    input             enable,
    // datos
    input      [31:0] alu_result_in,
    input      [31:0] rs2_data_in,     // dato a guardar (store), ya forwardeado
    input      [4:0]  rs2_in,          // para el forwarding de store (MEM->MEM)
    input      [4:0]  rd_in,
    input      [31:0] pc_in,
    input      [31:0] pc_plus4_in,
    input      [2:0]  funct3_in,       // ancho/signo de load-store
    // control
    input             valid_in,
    input             mem_read_in,
    input             mem_write_in,
    input             reg_write_in,
    input      [1:0]  mem_to_reg_in,
    input             halt_in,
    // salidas
    output reg [31:0] alu_result_out,
    output reg [31:0] rs2_data_out,
    output reg [4:0]  rs2_out,
    output reg [4:0]  rd_out,
    output reg [31:0] pc_out,
    output reg [31:0] pc_plus4_out,
    output reg [2:0]  funct3_out,
    output reg        valid_out,
    output reg        mem_read_out,
    output reg        mem_write_out,
    output reg        reg_write_out,
    output reg [1:0]  mem_to_reg_out,
    output reg        halt_out
);

always @(posedge clk) begin
    if (reset) begin
        alu_result_out <= 32'd0;
        rs2_data_out   <= 32'd0;
        rs2_out        <= 5'd0;
        rd_out         <= 5'd0;
        pc_out         <= 32'd0;
        pc_plus4_out   <= 32'd0;
        funct3_out     <= 3'd0;
        valid_out      <= 1'b0;
        mem_read_out   <= 1'b0;
        mem_write_out  <= 1'b0;
        reg_write_out  <= 1'b0;
        mem_to_reg_out <= 2'd0;
        halt_out       <= 1'b0;
    end else if (enable) begin
        alu_result_out <= alu_result_in;
        rs2_data_out   <= rs2_data_in;
        rs2_out        <= rs2_in;
        rd_out         <= rd_in;
        pc_out         <= pc_in;
        pc_plus4_out   <= pc_plus4_in;
        funct3_out     <= funct3_in;
        valid_out      <= valid_in;
        mem_read_out   <= mem_read_in;
        mem_write_out  <= mem_write_in;
        reg_write_out  <= reg_write_in;
        mem_to_reg_out <= mem_to_reg_in;
        halt_out       <= halt_in;
    end
end

endmodule

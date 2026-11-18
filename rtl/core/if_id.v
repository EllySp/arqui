`timescale 1ns / 1ps

module if_id (
    input             clk,
    input             reset,
    input             enable,
    input             flush,
    input             valid_in,
    input      [31:0] pc_in,
    input      [31:0] pc_plus4_in,
    input      [31:0] instr_in,
    output reg        valid_out,
    output reg [31:0] pc_out,
    output reg [31:0] pc_plus4_out,
    output reg [31:0] instr_out
);

localparam NOP = 32'h00000013;   // addi x0, x0, 0

always @(posedge clk) begin
    if (reset) begin
        valid_out    <= 1'b0;
        pc_out       <= 32'd0;
        pc_plus4_out <= 32'd0;
        instr_out    <= NOP;
    end else if (enable) begin
        if (flush) begin
            valid_out    <= 1'b0;
            pc_out       <= 32'd0;
            pc_plus4_out <= 32'd0;
            instr_out    <= NOP;
        end else begin
            valid_out    <= valid_in;
            pc_out       <= pc_in;
            pc_plus4_out <= pc_plus4_in;
            instr_out    <= instr_in;
        end
    end
end

endmodule

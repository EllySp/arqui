`include "alu_opcodes.vh"
`timescale 1ns / 1ps
// ============================================================================
// ALU de 32 bits para RV32I
// Soporta las 10 operaciones del set + PASS_B (para LUI)
// ============================================================================
module alu (
    input      [31:0] in_a,        // operando A (rs1, ya forwardeado)
    input      [31:0] in_b,        // operando B (rs2 o inmediato)
    input      [3:0]  in_op,       // codigo de operacion (viene de alu_control)
    output reg [31:0] out_result,
    output            out_zero     // 1 si el resultado es 0 (para beq/bne)
);

always @(*) begin
    case (in_op)
        `ALU_ADD:    out_result = in_a + in_b;
        `ALU_SUB:    out_result = in_a - in_b;
        `ALU_AND:    out_result = in_a & in_b;
        `ALU_OR:     out_result = in_a | in_b;
        `ALU_XOR:    out_result = in_a ^ in_b;
        // los shifts solo miran los 5 bits bajos de B (shamt)
        `ALU_SLL:    out_result = in_a << in_b[4:0];
        `ALU_SRL:    out_result = in_a >> in_b[4:0];
        `ALU_SRA:    out_result = $signed(in_a) >>> in_b[4:0];
        `ALU_SLT:    out_result = ($signed(in_a) < $signed(in_b)) ? 32'd1 : 32'd0;
        `ALU_SLTU:   out_result = (in_a < in_b) ? 32'd1 : 32'd0;
        `ALU_PASS_B: out_result = in_b;
        default:    out_result = 32'd0;
    endcase
end

assign out_zero = (out_result == 32'd0);

endmodule

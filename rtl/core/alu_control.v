`include "alu_control_op.vh"
`include "alu_opcodes.vh"
`timescale 1ns / 1ps
// ============================================================================
// ALU Control: traduce (alu_op, funct3, funct7[5]) al codigo de 4 bits de la ALU
//
// alu_op (viene de la control unit):
//   000 -> ADD  (loads, stores, jalr: calculan direccion)
//   001 -> SUB  (beq/bne: comparan restando)
//   010 -> R-type: decodificar con funct3 + funct7[5]
//   011 -> I-type: decodificar con funct3 (+ funct7[5] solo para srli/srai)
//   100 -> PASS_B (lui: el resultado es el inmediato)
// ============================================================================
module alu_control (
    input      [2:0] alu_op,
    input      [2:0] funct3,
    input            funct7_5,     // bit 30 de la instruccion
    output reg [3:0] alu_ctrl
);

always @(*) begin
    case (alu_op)
        `ALU_C_ADD: alu_ctrl = `ALU_ADD;
        `ALU_C_SUB: alu_ctrl = `ALU_SUB;
        `ALU_C_PASSB: alu_ctrl = `ALU_PASS_B;

        // R-type: funct7[5] distingue add/sub y srl/sra
        `ALU_C_RTYPE: begin
            case (funct3)
                3'b000:  alu_ctrl = funct7_5 ? `ALU_SUB : `ALU_ADD;
                3'b001:  alu_ctrl = `ALU_SLL;
                3'b010:  alu_ctrl = `ALU_SLT;
                3'b011:  alu_ctrl = `ALU_SLTU;
                3'b100:  alu_ctrl = `ALU_XOR;
                3'b101:  alu_ctrl = funct7_5 ? `ALU_SRA : `ALU_SRL;
                3'b110:  alu_ctrl = `ALU_OR;
                3'b111:  alu_ctrl = `ALU_AND;
                default: alu_ctrl = `ALU_ADD;
            endcase
        end

        // I-type: funct7[5] solo es valido en srli/srai (ahi es imm[10])
        `ALU_C_ITYPE: begin
            case (funct3)
                3'b000:  alu_ctrl = `ALU_ADD;                        // addi
                3'b001:  alu_ctrl = `ALU_SLL;                        // slli
                3'b010:  alu_ctrl = `ALU_SLT;                        // slti
                3'b011:  alu_ctrl = `ALU_SLTU;                       // sltiu
                3'b100:  alu_ctrl = `ALU_XOR;                        // xori
                3'b101:  alu_ctrl = funct7_5 ? `ALU_SRA : `ALU_SRL;   // srli/srai
                3'b110:  alu_ctrl = `ALU_OR;                         // ori
                3'b111:  alu_ctrl = `ALU_AND;                        // andi
                default: alu_ctrl = `ALU_ADD;
            endcase
        end

        default: alu_ctrl = `ALU_ADD;
    endcase
end

endmodule

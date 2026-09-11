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

localparam ALU_ADD    = 4'b0000;
localparam ALU_SUB    = 4'b0001;
localparam ALU_AND    = 4'b0010;
localparam ALU_OR     = 4'b0011;
localparam ALU_XOR    = 4'b0100;
localparam ALU_SLL    = 4'b0101;
localparam ALU_SRL    = 4'b0110;
localparam ALU_SRA    = 4'b0111;
localparam ALU_SLT    = 4'b1000;
localparam ALU_SLTU   = 4'b1001;
localparam ALU_PASS_B = 4'b1010;

always @(*) begin
    case (alu_op)
        3'b000: alu_ctrl = ALU_ADD;
        3'b001: alu_ctrl = ALU_SUB;
        3'b100: alu_ctrl = ALU_PASS_B;

        // R-type: funct7[5] distingue add/sub y srl/sra
        3'b010: begin
            case (funct3)
                3'b000:  alu_ctrl = funct7_5 ? ALU_SUB : ALU_ADD;
                3'b001:  alu_ctrl = ALU_SLL;
                3'b010:  alu_ctrl = ALU_SLT;
                3'b011:  alu_ctrl = ALU_SLTU;
                3'b100:  alu_ctrl = ALU_XOR;
                3'b101:  alu_ctrl = funct7_5 ? ALU_SRA : ALU_SRL;
                3'b110:  alu_ctrl = ALU_OR;
                3'b111:  alu_ctrl = ALU_AND;
                default: alu_ctrl = ALU_ADD;
            endcase
        end

        // I-type: funct7[5] solo es valido en srli/srai (ahi es imm[10])
        3'b011: begin
            case (funct3)
                3'b000:  alu_ctrl = ALU_ADD;                        // addi
                3'b001:  alu_ctrl = ALU_SLL;                        // slli
                3'b010:  alu_ctrl = ALU_SLT;                        // slti
                3'b011:  alu_ctrl = ALU_SLTU;                       // sltiu
                3'b100:  alu_ctrl = ALU_XOR;                        // xori
                3'b101:  alu_ctrl = funct7_5 ? ALU_SRA : ALU_SRL;   // srli/srai
                3'b110:  alu_ctrl = ALU_OR;                         // ori
                3'b111:  alu_ctrl = ALU_AND;                        // andi
                default: alu_ctrl = ALU_ADD;
            endcase
        end

        default: alu_ctrl = ALU_ADD;
    endcase
end

endmodule

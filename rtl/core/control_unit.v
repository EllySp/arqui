`include "opcodes.vh"
`include "mem_to_reg.vh"
`include "alu_control_op.vh"
`timescale 1ns / 1ps
// ============================================================================
// Control Unit principal: decodifica el opcode y genera TODAS las senales
// de control del datapath. Cualquier opcode desconocido sale como NOP.
// ============================================================================
module control_unit (
    input      [6:0] opcode,
    output reg [2:0] alu_op,      // ver alu_control
    output reg       alu_src,     // 0: rs2, 1: inmediato
    output reg       mem_read,
    output reg       mem_write,
    output reg       reg_write,
    output reg [1:0] mem_to_reg,  // 00: ALU, 01: memoria, 10: PC+4 (jal/jalr)
    output reg       branch,      // beq / bne
    output reg       jump,        // jal / jalr
    output reg       is_jalr,     // distingue jalr de jal (el target cambia)
    output reg       halt         // instruccion HALT (custom)
);

always @(*) begin
    // Valores por defecto = NOP (no escribe nada, no lee/escribe memoria)
    alu_op     = `ALU_C_ADD;
    alu_src    = 1'b0;
    mem_read   = 1'b0;
    mem_write  = 1'b0;
    reg_write  = 1'b0;
    mem_to_reg = `MTR_ALU;
    branch     = 1'b0;
    jump       = 1'b0;
    is_jalr    = 1'b0;
    halt       = 1'b0;

    case (opcode)
        `OPC_RTYPE: begin
            alu_op     = `ALU_C_RTYPE;
            alu_src    = 1'b0;
            reg_write  = 1'b1;
        end

        `OPC_ITYPE: begin
            alu_op     = `ALU_C_ITYPE;
            alu_src    = 1'b1;
            reg_write  = 1'b1;
        end

        `OPC_LOAD: begin
            alu_op     = `ALU_C_ADD;        // suma: base + offset
            alu_src    = 1'b1;
            mem_read   = 1'b1;
            reg_write  = 1'b1;
            mem_to_reg = `MTR_MEM;
        end

        `OPC_STORE: begin
            alu_op     = `ALU_C_ADD;        // suma: base + offset
            alu_src    = 1'b1;
            mem_write  = 1'b1;
        end

        `OPC_BRANCH: begin
            alu_op     = `ALU_C_SUB;        // resta para comparar (flag zero)
            alu_src    = 1'b0;
            branch     = 1'b1;
        end

        `OPC_JAL: begin
            jump       = 1'b1;
            reg_write  = 1'b1;
            mem_to_reg = `MTR_PC4;         // rd = PC+4 (direccion de retorno)
        end

        `OPC_JALR: begin
            alu_op     = `ALU_C_ADD;        // suma: rs1 + inmediato = target
            alu_src    = 1'b1;
            jump       = 1'b1;
            is_jalr    = 1'b1;
            reg_write  = 1'b1;
            mem_to_reg = `MTR_PC4;
        end

        `OPC_LUI: begin
            alu_op     = `ALU_C_PASSB;        // PASS_B: resultado = inmediato
            alu_src    = 1'b1;
            reg_write  = 1'b1;
        end

        `OPC_HALT: begin
            halt       = 1'b1;          // todo lo demas queda en 0
        end

        default: ; // NOP: ya esta todo en cero
    endcase
end

endmodule

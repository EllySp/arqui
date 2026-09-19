`timescale 1ns / 1ps
// ============================================================================
// Control Unit principal: decodifica el opcode y genera TODAS las senales
// de control del datapath. Cualquier opcode desconocido sale como NOP
// (todo en cero) -> importante para la pregunta "que pasa si no hay HALT".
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

// Opcodes RV32I
localparam OPC_RTYPE  = 7'b0110011;
localparam OPC_ITYPE  = 7'b0010011;
localparam OPC_LOAD   = 7'b0000011;
localparam OPC_STORE  = 7'b0100011;
localparam OPC_BRANCH = 7'b1100011;
localparam OPC_JAL    = 7'b1101111;
localparam OPC_JALR   = 7'b1100111;
localparam OPC_LUI    = 7'b0110111;
localparam OPC_HALT   = 7'b1110011;   // ecall -> lo usamos como HALT

always @(*) begin
    // Valores por defecto = NOP (no escribe nada, no lee/escribe memoria)
    alu_op     = 3'b000;
    alu_src    = 1'b0;
    mem_read   = 1'b0;
    mem_write  = 1'b0;
    reg_write  = 1'b0;
    mem_to_reg = 2'b00;
    branch     = 1'b0;
    jump       = 1'b0;
    is_jalr    = 1'b0;
    halt       = 1'b0;

    case (opcode)
        OPC_RTYPE: begin
            alu_op     = 3'b010;
            alu_src    = 1'b0;
            reg_write  = 1'b1;
        end

        OPC_ITYPE: begin
            alu_op     = 3'b011;
            alu_src    = 1'b1;
            reg_write  = 1'b1;
        end

        OPC_LOAD: begin
            alu_op     = 3'b000;        // suma: base + offset
            alu_src    = 1'b1;
            mem_read   = 1'b1;
            reg_write  = 1'b1;
            mem_to_reg = 2'b01;
        end

        OPC_STORE: begin
            alu_op     = 3'b000;        // suma: base + offset
            alu_src    = 1'b1;
            mem_write  = 1'b1;
        end

        OPC_BRANCH: begin
            alu_op     = 3'b001;        // resta para comparar (flag zero)
            alu_src    = 1'b0;
            branch     = 1'b1;
        end

        OPC_JAL: begin
            jump       = 1'b1;
            reg_write  = 1'b1;
            mem_to_reg = 2'b10;         // rd = PC+4 (direccion de retorno)
        end

        OPC_JALR: begin
            alu_op     = 3'b000;        // suma: rs1 + inmediato = target
            alu_src    = 1'b1;
            jump       = 1'b1;
            is_jalr    = 1'b1;
            reg_write  = 1'b1;
            mem_to_reg = 2'b10;
        end

        OPC_LUI: begin
            alu_op     = 3'b100;        // PASS_B: resultado = inmediato
            alu_src    = 1'b1;
            reg_write  = 1'b1;
        end

        OPC_HALT: begin
            halt       = 1'b1;          // todo lo demas queda en 0
        end

        default: ; // NOP: ya esta todo en cero
    endcase
end

endmodule

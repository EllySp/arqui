`include "opcodes.vh"
`timescale 1ns / 1ps
// ============================================================================
// Immediate Generator tiene una unica responsabilidad,
//  arma el inmediato de 32 bits segun el formato.
// Los campos de inmediato estan desordenados en la instruccion (especialmente 
// en la instrucciones B y J), aca se reordenan y se extiende el signo.
// ============================================================================
module immediate_generator (
    input      [31:0] instr,
    output reg [31:0] imm
);

wire [6:0] opcode = instr[6:0];

always @(*) begin
    case (opcode)
        // I-type (ALU inmediatas, loads, jalr): imm[11:0] = instr[31:20]
        `OPC_ITYPE, `OPC_LOAD, `OPC_JALR:
            imm = {{20{instr[31]}}, instr[31:20]};

        // S-type (stores): imm[11:5]=instr[31:25], imm[4:0]=instr[11:7]
        `OPC_STORE:
            imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};

        // B-type (branches): imm[12|11|10:5|4:1|0] =
        //                    instr[31| 7|30:25|11:8| - ], bit0 siempre 0
        `OPC_BRANCH:
            imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};

        // U-type (lui): imm[31:12] = instr[31:12], los 12 bajos en 0
        `OPC_LUI:
            imm = {instr[31:12], 12'b0};

        // J-type (jal): imm[20|19:12|11|10:1|0] =
        //               instr[31|19:12|20|30:21| - ], bit0 siempre 0
        `OPC_JAL:
            imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

        default:
            imm = 32'd0;
    endcase
end

endmodule

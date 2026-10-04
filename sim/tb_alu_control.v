`include "alu_control_op.vh"
`include "alu_opcodes.vh"
`timescale 1ns / 1ps
// ============================================================================
// Testbench de la ALU control: prueba las 10 operaciones + flag zero
// ============================================================================
module tb_alu_control;

reg  [2:0] alu_op;
reg  [2:0] funct3;
reg        funct7_5;
wire [3:0] alu_ctrl;

alu_control dut (
    .alu_op(alu_op), .funct3(funct3), .funct7_5(funct7_5),
    .alu_ctrl(alu_ctrl)
);

integer errors = 0;

task check(input [2:0] op, f3, input f7, input [3:0] expected);
begin
    alu_op = op; funct3 = f3; funct7_5 = f7;
    #10;
    if (alu_ctrl !== expected) begin
        errors = errors + 1;
        $display("ERROR: op=%b f3=%b f7_5=%b -> %b (esperado %b)",
                 op, f3, f7, alu_ctrl, expected);
    end
end
endtask

initial begin
    $display("=== TB ALU CONTROL ===");
    check(`ALU_C_ADD, 3'd0, 1'b0, `ALU_ADD);
    check(`ALU_C_SUB, 3'd0, 1'b0, `ALU_SUB);
    check(`ALU_C_ADD, 3'b111, 1'b1, `ALU_ADD);
    check(`ALU_C_SUB, 3'b111, 1'b1, `ALU_SUB);
    // R-Type instructions
    check(`ALU_C_RTYPE, 3'b000, 1'b0, `ALU_ADD);
    check(`ALU_C_RTYPE, 3'b000, 1'b1, `ALU_SUB);
    check(`ALU_C_RTYPE, 3'b100, 1'b0, `ALU_XOR);
    check(`ALU_C_RTYPE, 3'b110, 1'b0, `ALU_OR);
    check(`ALU_C_RTYPE, 3'b111, 1'b0, `ALU_AND);
    check(`ALU_C_RTYPE, 3'b001, 1'b0, `ALU_SLL);
    check(`ALU_C_RTYPE, 3'b101, 1'b0, `ALU_SRL);
    check(`ALU_C_RTYPE, 3'b101, 1'b1, `ALU_SRA);
    check(`ALU_C_RTYPE, 3'b010, 1'b0, `ALU_SLT);
    check(`ALU_C_RTYPE, 3'b011, 1'b0, `ALU_SLTU);
    // I-Type instructions
    check(`ALU_C_ITYPE, 3'b000, 1'b0, `ALU_ADD);
    check(`ALU_C_ITYPE, 3'b000, 1'b1, `ALU_ADD);
    check(`ALU_C_ITYPE, 3'b100, 1'b0, `ALU_XOR);
    check(`ALU_C_ITYPE, 3'b100, 1'b1, `ALU_XOR);
    check(`ALU_C_ITYPE, 3'b110, 1'b0, `ALU_OR);
    check(`ALU_C_ITYPE, 3'b110, 1'b1, `ALU_OR);
    check(`ALU_C_ITYPE, 3'b111, 1'b0, `ALU_AND);
    check(`ALU_C_ITYPE, 3'b111, 1'b1, `ALU_AND);
    check(`ALU_C_ITYPE, 3'b001, 1'b0, `ALU_SLL);
    check(`ALU_C_ITYPE, 3'b101, 1'b0, `ALU_SRL);
    check(`ALU_C_ITYPE, 3'b101, 1'b1, `ALU_SRA);
    check(`ALU_C_ITYPE, 3'b010, 1'b0, `ALU_SLT);
    check(`ALU_C_ITYPE, 3'b010, 1'b1, `ALU_SLT);
    check(`ALU_C_ITYPE, 3'b011, 1'b0, `ALU_SLTU);
    check(`ALU_C_ITYPE, 3'b011, 1'b1, `ALU_SLTU);

    check(`ALU_C_PASSB, 3'b000, 1'b0, `ALU_PASS_B);
    check(`ALU_C_PASSB, 3'b111, 1'b1, `ALU_PASS_B);

    if (errors == 0) $display("ALU: TODAS LAS PRUEBAS PASARON");
    else             $display("ALU: %0d ERRORES", errors);
    $finish;
end

endmodule

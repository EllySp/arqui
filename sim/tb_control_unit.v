`include "opcodes.vh"
`include "mem_to_reg.vh"
`include "alu_control_op.vh"
`timescale 1ns / 1ps
// ============================================================================
// Testbench de la control unit
// ============================================================================
module tb_control_unit;

reg  [6:0] opcode;
wire [2:0] alu_op;
wire       alu_src;
wire       mem_read;
wire       mem_write;
wire       reg_write;
wire [1:0] mem_to_reg;
wire       branch;
wire       jump;
wire       is_jalr;
wire       halt;

control_unit dut (
    .opcode(opcode), .alu_op(alu_op), .alu_src(alu_src), .mem_read(mem_read),
    .mem_write(mem_write), .reg_write(reg_write), .mem_to_reg(mem_to_reg), .branch(branch),
    .jump(jump), .is_jalr(is_jalr), .halt(halt)
);

integer errors = 0;

task check(input [6:0] opc, input [12:0] expected);
begin
    opcode = opc;
    #10;
    if ({alu_op, alu_src, mem_read, mem_write, reg_write, mem_to_reg, branch, jump, is_jalr, halt} !== expected) begin
        errors = errors + 1;
        $display("ERROR:\n\n",
                 "opcode=%b\texpected\tactual\n", opc,
                 "alu_op:    \t%b       \t%b\n", expected[12:10], alu_op,
                 "alu_src:   \t%b       \t%b\n", expected[9], alu_src,
                 "mem read:  \t%b       \t%b\n", expected[8], mem_read,
                 "mem write: \t%b       \t%b\n", expected[7], mem_write,
                 "reg write: \t%b       \t%b\n", expected[6], reg_write,
                 "mem to reg:\t%b       \t%b\n", expected[5:4], mem_to_reg,
                 "branch:    \t%b       \t%b\n", expected[3], branch,
                 "jump:      \t%b       \t%b\n", expected[2], jump,
                 "is jarl:   \t%b       \t%b\n", expected[1], is_jalr,
                 "halt:      \t%b       \t%b\n", expected[0], halt);
    end
end
endtask


initial begin
    $display("=== TB Control Unit ===");
    //                  alu_op        alu_src mem_r mem_w reg_w mem_to_reg branch jump  is_jarl halt
    check(`OPC_RTYPE,  {`ALU_C_RTYPE, 1'b0,   1'b0, 1'b0, 1'b1, `MTR_ALU,  1'b0,  1'b0, 1'b0,   1'b0});
    check(`OPC_ITYPE,  {`ALU_C_ITYPE, 1'b1,   1'b0, 1'b0, 1'b1, `MTR_ALU,  1'b0,  1'b0, 1'b0,   1'b0});
    check(`OPC_LOAD,   {`ALU_C_ADD,   1'b1,   1'b1, 1'b0, 1'b1, `MTR_MEM,  1'b0,  1'b0, 1'b0,   1'b0});
    check(`OPC_STORE,  {`ALU_C_ADD,   1'b1,   1'b0, 1'b1, 1'b0,  2'b00,    1'b0,  1'b0, 1'b0,   1'b0});
    check(`OPC_BRANCH, {`ALU_C_SUB,   1'b0,   1'b0, 1'b0, 1'b0, `MTR_ALU,  1'b1,  1'b0, 1'b0,   1'b0});
    check(`OPC_JAL,    { 3'b000,      1'b0,   1'b0, 1'b0, 1'b1, `MTR_PC4,  1'b0,  1'b1, 1'b0,   1'b0});
    check(`OPC_JALR,   {`ALU_C_ADD,   1'b1,   1'b0, 1'b0, 1'b1, `MTR_PC4,  1'b0,  1'b1, 1'b1,   1'b0});
    check(`OPC_LUI,    {`ALU_C_PASSB, 1'b1,   1'b0, 1'b0, 1'b1, `MTR_ALU,  1'b0,  1'b0, 1'b0,   1'b0});
    check(`OPC_HALT,   { 3'b000,      1'b0,   1'b0, 1'b0, 1'b0,  2'b00,    1'b0,  1'b0, 1'b0,   1'b1});
    // Unknown opcodes should return all in 0 (NOP)
    check(7'b1111111, 13'd0);

    if (errors == 0) $display("Control Unit: TODAS LAS PRUEBAS PASARON");
    else             $display("Control Unit: %0d ERRORES", errors);
    $finish;
end

endmodule

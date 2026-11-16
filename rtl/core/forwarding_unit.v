`include "forward_from.vh"
`include "mem_to_reg.vh"
`timescale 1ns / 1ps
// ============================================================================
// Forwarding Unit (cortocircuito): resuelve los riesgos de datos entre una
// instruccion en EX y sus productores que estan en MEM o en WB.
//
//   add x5, x1, x2      <- ya paso EX, su resultado esta en EX/MEM o MEM/WB
//   sub x6, x5, x3      <- esta en EX y necesita x5 AHORA
//
// En vez de esperar a que x5 se escriba en el banco, "cortocircuitamos" el
// resultado directo a la entrada de la ALU.
// ============================================================================
module forwarding_unit (
    input      [4:0] id_ex_rs1,
    input      [4:0] id_ex_rs2,
    input      [4:0] ex_mem_rd,
    input            ex_mem_reg_write,
    input      [1:0] ex_mem_mem_to_reg,
    input      [4:0] mem_wb_rd,
    input            mem_wb_reg_write,
    output reg [1:0] forward_a,
    output reg [1:0] forward_b
);

// Un load todavia no tiene el dato en EX/MEM (recien aparece al final de MEM):
// ese caso lo cubre el stall de load-use y el forwarding MEM/WB.
wire ex_mem_forwardable = ex_mem_reg_write && (ex_mem_mem_to_reg != `MTR_MEM);

always @(*) begin
    // ---------------- operando A (rs1) ----------------
    if (ex_mem_forwardable && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs1))
        forward_a = `FW_EX_MEM;
    else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs1))
        forward_a = `FW_MEM_WB;
    else
        forward_a = `FW_NA;

    // ---------------- operando B (rs2) ----------------
    if (ex_mem_forwardable && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs2))
        forward_b = `FW_EX_MEM;
    else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs2))
        forward_b = `FW_MEM_WB;
    else
        forward_b = `FW_NA;
end

endmodule

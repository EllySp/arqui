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
//
//   forward_x = 10 -> tomar de EX/MEM (productor en MEM)  <- PRIORIDAD
//   forward_x = 01 -> tomar de MEM/WB (productor en WB)
//   forward_x = 00 -> tomar del banco de registros (ID/EX)
//
// La prioridad de EX/MEM es clave: si dos instrucciones seguidas escriben el
// mismo registro, el valor valido es el de la MAS RECIENTE.
// ============================================================================
module forwarding_unit (
    input      [4:0] id_ex_rs1,
    input      [4:0] id_ex_rs2,
    input      [4:0] ex_mem_rd,
    input            ex_mem_reg_write,
    input      [4:0] mem_wb_rd,
    input            mem_wb_reg_write,
    output reg [1:0] forward_a,
    output reg [1:0] forward_b
);

always @(*) begin
    // ---------------- operando A (rs1) ----------------
    if (ex_mem_reg_write && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs1))
        forward_a = 2'b10;
    else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs1))
        forward_a = 2'b01;
    else
        forward_a = 2'b00;

    // ---------------- operando B (rs2) ----------------
    if (ex_mem_reg_write && (ex_mem_rd != 5'd0) && (ex_mem_rd == id_ex_rs2))
        forward_b = 2'b10;
    else if (mem_wb_reg_write && (mem_wb_rd != 5'd0) && (mem_wb_rd == id_ex_rs2))
        forward_b = 2'b01;
    else
        forward_b = 2'b00;
end

endmodule

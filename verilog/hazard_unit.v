`timescale 1ns / 1ps
// ============================================================================
// Hazard Detection Unit: detecta el UNICO riesgo que no se puede resolver
// con forwarding: el "load-use".
//
//   lw   x5, 0(x6)      <- en EX (su dato recien aparece al final de MEM)
//   add  x7, x5, x8     <- en ID: NECESITA x5 en EX -> hay que frenar 1 ciclo
//
// Se fija si la instruccion en EX es un load (mem_read) y si su rd es uno
// de los registros fuente que la instruccion en ID usa EN EX. Si es asi:
//   - congela el PC
//   - congela IF/ID
//   - mete una burbuja en ID/EX
// (todo eso lo hace processor.v con la senal "stall")
//
// uses_rs1 / uses_rs2 evitan stalls falsos:
// - jal y lui tienen inmediato en los bits de rs1: no se compara rs1.
// - las tipo I tienen inmediato en los bits de rs2: no se compara rs2.
// - los STORE tampoco comparan rs2: el dato del store NO se usa en EX (solo
//   la direccion, que viene de rs1+imm); el dato recien se necesita en MEM y
//   ahi lo entrega el forwarding MEM/WB -> MEM (store_fwd). Por eso
//   "lw x5; sw x5" NO genera stall: el store espera el dato sin frenar.
// ============================================================================
module hazard_unit (
    input  [4:0] if_id_rs1,
    input  [4:0] if_id_rs2,
    input        if_id_uses_rs1,   // 0 en jal/lui (esos bits son inmediato)
    input        if_id_uses_rs2,   // 1 solo para R-type y B-type
    input  [4:0] id_ex_rd,
    input        id_ex_mem_read,   // la instruccion en EX es un load
    output       stall
);

assign stall = id_ex_mem_read &&
               (id_ex_rd != 5'd0) &&
               ((if_id_uses_rs1 && (id_ex_rd == if_id_rs1)) ||
                (if_id_uses_rs2 && (id_ex_rd == if_id_rs2)));

endmodule

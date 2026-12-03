// forward_from.vh
`ifndef FORWARD_FROM_VH
`define FORWARD_FROM_VH

// 10 -> tomar de EX/MEM (productor en MEM)  <- PRIORIDAD
// 01 -> tomar de MEM/WB (productor en WB)
// 00 -> tomar del banco de registros (ID/EX)

`define FW_EX_MEM (2'b10)
`define FW_MEM_WB (2'b01)
`define FW_NA     (2'b00)

`endif

// debug_map.vh
`ifndef DEBUG_MAP_VH
`define DEBUG_MAP_VH

// Mapa de direcciones para la debug unit (palabras de 32 bits):
//   0 .. 31  -> x0 .. x31
//   32.. 63  -> memoria de datos, palabras 0..31 (primeros 128 bytes)
//   64       -> PC actual
//   65       -> IF/ID: {valid, pc[30:0]}
//   66       -> IF/ID: instruccion
//   67       -> ID/EX: {valid, pc[30:0]}
//   68       -> ID/EX: dato rs1
//   69       -> ID/EX: dato rs2
//   70       -> ID/EX: inmediato
//   71       -> ID/EX: control empaquetado
//   72       -> EX/MEM: resultado ALU
//   73       -> EX/MEM: dato de store
//   74       -> EX/MEM: control empaquetado
//   75       -> MEM/WB: resultado ALU
//   76       -> MEM/WB: dato leido de memoria
//   77       -> WB: dato final que vuelve al banco
//   78       -> EX/MEM: {valid, pc[30:0]}
//   79       -> MEM/WB: {valid, pc[30:0]}
// ==========================================================================

`define DEB_MAP_REGS_ADDR_LO 8'd0
`define DEB_MAP_REGS_ADDR_HI (`DEB_MAP_REGS_ADDR_LO + 8'd31)
`define DEB_MAP_MEM_ADDR_LO 8'd32
`define DEB_MAP_MEM_ADDR_HI (`DEB_MAP_MEM_ADDR_LO + 8'd31)
`define DEB_MAP_PC 8'd64
`define DEB_MAP_IF_ID_PC 8'd65
`define DEB_MAP_IF_ID_INST 8'd66
`define DEB_MAP_ID_EX_PC 8'd67
`define DEB_MAP_ID_EX_RS1 8'd68
`define DEB_MAP_ID_EX_RS2 8'd69
`define DEB_MAP_ID_EX_IMM 8'd70
`define DEB_MAP_ID_EX_CTRL 8'd71
`define DEB_MAP_EX_MEM_ALU 8'd72
`define DEB_MAP_EX_MEM_STR 8'd73
`define DEB_MAP_EX_MEM_CTRL 8'd74
`define DEB_MAP_MEM_WB_ALU 8'd75
`define DEB_MAP_MEM_WB_MEM 8'd76
`define DEB_MAP_WB 8'd77
`define DEB_MAP_EX_MEM_PC 8'd78
`define DEB_MAP_MEM_WB_PC 8'd79

`endif

`include "mem_to_reg.vh"
`include "debug_map.vh"
`include "forward_from.vh"
`timescale 1ns / 1ps
// ============================================================================
// PROCESSOR: pipeline RV32I de 5 etapas (IF - ID - EX - MEM - WB)
//
// Caracteristicas:
// - Saltos y branches se resuelven en EX (prediccion: no tomado, penalty 2)
// - Forwarding EX/MEM -> EX y MEM/WB -> EX
// - Forwarding MEM/WB -> MEM para el dato de los store (load seguido de store)
// - Stall de 1 ciclo por load-use (hazard unit)
// - Bypass WB -> ID dentro del banco de registros
// - HALT viaja por el pipeline: cuando llega a WB, el pipeline quedo vacio
// - clock_enable: el datapath avanza solo cuando esta en 1.
//   El clock nunca se corta: se habilita/inhibe el avance.
// - Mux de lectura para la debug unit: registros, memoria de datos y latches
// ============================================================================
module processor #(
    parameter IMEM_DEPTH = 256,                 // palabras (1 KB)
    parameter DMEM_DEPTH = 1024                 // bytes   (1 KB)
)(
    input             clk,
    input             reset,                    // reset del procesador (sys + debug)
    input             clock_enable,             // lo maneja la debug unit
    // carga de programa (debug unit)
    input             imem_debug_we,
    input      [31:0] imem_debug_waddr,
    input      [31:0] imem_debug_wdata,
    // limpieza de la memoria de datos (debug unit)
    input             dmem_debug_we,
    input      [31:0] dmem_debug_waddr,
    input      [31:0] dmem_debug_wdata,
    // lectura de estado (debug unit)
    input      [7:0]  debug_addr,
    output reg [31:0] debug_data,
    output            halt_done
);

// ==========================================================================
// DECLARACION DE TODAS LAS SENALES (agrupadas por etapa)
// ==========================================================================

// ---- IF ----
reg  [31:0] pc;
wire [31:0] pc_plus4;
wire [31:0] if_instr;
wire [31:0] next_pc;
wire        pc_enable;
wire        inconditional;
wire [31:0] jal_target;

// ---- IF/ID latch ----
wire [31:0] if_id_pc, if_id_pc_plus4, if_id_instr;
wire        if_id_valid, if_id_flush, if_id_enable;

// ---- ID ----
wire [6:0]  id_opcode;
wire [4:0]  id_rs1, id_rs2, id_rd;
wire [2:0]  id_funct3;
wire        id_funct7_5;
wire        halt_in_id;
wire        id_uses_rs1, id_uses_rs2;
wire [2:0]  id_alu_op;
wire        id_alu_src, id_mem_read, id_mem_write, id_reg_write;
wire [1:0]  id_mem_to_reg;
wire        id_branch, id_jump, id_is_jalr, id_halt;
wire [31:0] rf_rs1_data, rf_rs2_data, rf_debug_data;
wire [31:0] id_imm;
wire        stall;

// ---- ID/EX latch ----
wire [31:0] id_ex_pc, id_ex_pc_plus4, id_ex_rs1_data, id_ex_rs2_data, id_ex_imm;
wire [4:0]  id_ex_rs1, id_ex_rs2, id_ex_rd;
wire [2:0]  id_ex_funct3;
wire        id_ex_funct7_5;
wire [2:0]  id_ex_alu_op;
wire        id_ex_alu_src, id_ex_mem_read, id_ex_mem_write, id_ex_reg_write;
wire [1:0]  id_ex_mem_to_reg;
wire        id_ex_branch, id_ex_jump, id_ex_is_jalr, id_ex_halt;
wire        id_ex_valid, id_ex_flush;

// ---- EX ----
wire [1:0]  forward_a, forward_b;
wire [31:0] ex_mem_fwd_data;
wire [31:0] alu_a, fwd_b, alu_b, alu_result;
wire [3:0]  alu_ctrl;
wire        alu_zero;
wire [31:0] pc_imm_target;
wire        take_branch;
wire        pc_src;
wire [31:0] jump_target;

// ---- EX/MEM latch ----
wire [31:0] ex_mem_alu_result, ex_mem_rs2_data, ex_mem_pc, ex_mem_pc_plus4;
wire [4:0]  ex_mem_rs2, ex_mem_rd;
wire [2:0]  ex_mem_funct3;
wire        ex_mem_valid, ex_mem_mem_read, ex_mem_mem_write, ex_mem_reg_write;
wire [1:0]  ex_mem_mem_to_reg;
wire        ex_mem_halt;

// ---- MEM ----
wire        store_fwd;
wire [31:0] store_data;
wire [31:0] dmem_rdata, dmem_debug_rdata;
wire [31:0] dmem_debug_byte_addr;

// ---- MEM/WB latch ----
wire [31:0] mem_wb_alu_result, mem_wb_mem_data, mem_wb_pc, mem_wb_pc_plus4;
wire [4:0]  mem_wb_rd;
wire        mem_wb_valid, mem_wb_reg_write;
wire [1:0]  mem_wb_mem_to_reg;
wire        mem_wb_halt;

// ---- WB ----
wire        wb_reg_write;
wire [4:0]  wb_rd;
wire [31:0] wb_write_data;

// ---- HALT ----
reg         halted;
wire        cpu_enable;

// ==========================================================================
// ============================ ETAPA IF ====================================
// ==========================================================================
assign cpu_enable = clock_enable && !halted;
assign pc_plus4  = pc + 32'd4;
assign next_pc   = pc_src ? jump_target : inconditional ? jal_target : pc_plus4;
// Si hay un salto/branch tomado (pc_src), el PC DEBE actualizarse aunque
// en IF/ID haya un HALT del camino secuencial (ese HALT se flushea).
// Si no priorizamos pc_src, un jalr justo antes de un halt en memoria
// nunca redirige el PC y el programa se pierde.
assign pc_enable = cpu_enable && !stall && (!halt_in_id || pc_src);

always @(posedge clk) begin
    if (reset)
        pc <= 32'd0;
    else if (pc_enable)
        pc <= next_pc;
end

instruction_memory #(.DEPTH_WORDS(IMEM_DEPTH)) imem (
    .clk         (clk),
    .pc          (pc),
    .instr       (if_instr),
    .debug_we    (imem_debug_we),
    .debug_waddr (imem_debug_waddr),
    .debug_wdata (imem_debug_wdata)
);

assign inconditional = (if_instr[6:0] == `OPC_JAL);
assign jal_target = pc + {{11{if_instr[31]}}, if_instr[31], if_instr[19:12], if_instr[20], if_instr[30:21], 1'b0};

// ============================ Latch IF/ID =================================
// flush: salto tomado (mata lo que se busco de mas) o halt en ID (drenado)
assign if_id_flush  = pc_src || halt_in_id;
assign if_id_enable = cpu_enable && !stall;

if_id latch_if_id (
    .clk           (clk),
    .reset         (reset),
    .enable        (if_id_enable),
    .flush         (if_id_flush),
    .valid_in      (1'b1),
    .pc_in         (pc),
    .pc_plus4_in   (pc_plus4),
    .instr_in      (if_instr),
    .valid_out     (if_id_valid),
    .pc_out        (if_id_pc),
    .pc_plus4_out  (if_id_pc_plus4),
    .instr_out     (if_id_instr)
);

// ==========================================================================
// ============================ ETAPA ID ====================================
// ==========================================================================
assign id_opcode   = if_id_instr[6:0];
assign id_rs1      = if_id_instr[19:15];
assign id_rs2      = if_id_instr[24:20];
assign id_rd       = if_id_instr[11:7];
assign id_funct3   = if_id_instr[14:12];
assign id_funct7_5 = if_id_instr[30];

assign halt_in_id = (id_opcode == `OPC_HALT);

// Que formatos leen realmente cada fuente EN LA ETAPA EX:
// - rs1 se usa en EX (direccion u operando): R, I-ALU, LOAD, STORE, BRANCH, JALR
//   (jal y lui NO: esos bits son del inmediato -> no hay que compararlos,
//    evita stalls falsos)
// - rs2 se usa en EX: R-type y BRANCH (operando/comparando)
//   Los STORE NO: el dato del store recien se necesita en MEM, y ahi lo
//   cubre el forwarding MEM/WB -> MEM (store_fwd). Por eso lw;sw NO frena.
assign id_uses_rs1 = (id_opcode == `OPC_RTYPE)  ||   // R-type
                     (id_opcode == `OPC_ITYPE)  ||   // I-type ALU
                     (id_opcode == `OPC_LOAD)   ||   // load (base)
                     (id_opcode == `OPC_STORE)  ||   // store (base)
                     (id_opcode == `OPC_BRANCH) ||   // branch
                     (id_opcode == `OPC_JALR);     // jalr (base)

assign id_uses_rs2 = (id_opcode == `OPC_RTYPE) ||   // R-type
                     (id_opcode == `OPC_BRANCH);     // branch

control_unit control (
    .opcode     (id_opcode),
    .alu_op     (id_alu_op),
    .alu_src    (id_alu_src),
    .mem_read   (id_mem_read),
    .mem_write  (id_mem_write),
    .reg_write  (id_reg_write),
    .mem_to_reg (id_mem_to_reg),
    .branch     (id_branch),
    .jump       (id_jump),
    .is_jalr    (id_is_jalr),
    .halt       (id_halt)
);

register_file regfile (
    .clk        (clk),
    .reset      (reset),
    .we         (wb_reg_write && cpu_enable),
    .waddr      (wb_rd),
    .wdata      (wb_write_data),
    .raddr1     (id_rs1),
    .raddr2     (id_rs2),
    .debug_addr (debug_addr[4:0]),
    .rdata1     (rf_rs1_data),
    .rdata2     (rf_rs2_data),
    .debug_data (rf_debug_data)
);

immediate_generator imm_gen (
    .instr (if_id_instr),
    .imm   (id_imm)
);

hazard_unit hu (
    .if_id_rs1       (id_rs1),
    .if_id_rs2       (id_rs2),
    .if_id_uses_rs1  (id_uses_rs1),
    .if_id_uses_rs2  (id_uses_rs2),
    .id_ex_rd        (id_ex_rd),
    .id_ex_mem_read  (id_ex_mem_read),
    .stall           (stall)
);

// ============================ Latch ID/EX =================================
// burbuja cuando hay stall (load-use) o cuando un salto tomado mata la
// instruccion que venia atras
assign id_ex_flush = pc_src || stall;

id_ex latch_id_ex (
    .clk             (clk),
    .reset           (reset),
    .enable          (cpu_enable),
    .flush           (id_ex_flush),
    .valid_in        (if_id_valid),
    .pc_in           (if_id_pc),
    .pc_plus4_in     (if_id_pc_plus4),
    .rs1_data_in     (rf_rs1_data),
    .rs2_data_in     (rf_rs2_data),
    .imm_in          (id_imm),
    .rs1_in          (id_rs1),
    .rs2_in          (id_rs2),
    .rd_in           (id_rd),
    .funct3_in       (id_funct3),
    .funct7_5_in     (id_funct7_5),
    .alu_op_in       (id_alu_op),
    .alu_src_in      (id_alu_src),
    .mem_read_in     (id_mem_read),
    .mem_write_in    (id_mem_write),
    .reg_write_in    (id_reg_write),
    .mem_to_reg_in   (id_mem_to_reg),
    .branch_in       (id_branch),
    .jump_in         (id_jump),
    .is_jalr_in      (id_is_jalr),
    .halt_in         (id_halt),
    .valid_out       (id_ex_valid),
    .pc_out          (id_ex_pc),
    .pc_plus4_out    (id_ex_pc_plus4),
    .rs1_data_out    (id_ex_rs1_data),
    .rs2_data_out    (id_ex_rs2_data),
    .imm_out         (id_ex_imm),
    .rs1_out         (id_ex_rs1),
    .rs2_out         (id_ex_rs2),
    .rd_out          (id_ex_rd),
    .funct3_out      (id_ex_funct3),
    .funct7_5_out    (id_ex_funct7_5),
    .alu_op_out      (id_ex_alu_op),
    .alu_src_out     (id_ex_alu_src),
    .mem_read_out    (id_ex_mem_read),
    .mem_write_out   (id_ex_mem_write),
    .reg_write_out   (id_ex_reg_write),
    .mem_to_reg_out  (id_ex_mem_to_reg),
    .branch_out      (id_ex_branch),
    .jump_out        (id_ex_jump),
    .is_jalr_out     (id_ex_is_jalr),
    .halt_out        (id_ex_halt)
);

// ==========================================================================
// ============================ ETAPA EX ====================================
// ==========================================================================
forwarding_unit fwd_unit (
    .id_ex_rs1         (id_ex_rs1),
    .id_ex_rs2         (id_ex_rs2),
    .ex_mem_rd         (ex_mem_rd),
    .ex_mem_reg_write  (ex_mem_reg_write),
    .ex_mem_mem_to_reg (ex_mem_mem_to_reg),
    .mem_wb_rd         (wb_rd),
    .mem_wb_reg_write  (wb_reg_write),
    .forward_a         (forward_a),
    .forward_b         (forward_b)
);

// jal/jalr escriben PC+4, no el resultado de la ALU: si hay que forwardear
// desde EX/MEM, el dato valido depende de mem_to_reg.
assign ex_mem_fwd_data = (ex_mem_mem_to_reg == `MTR_PC4) ? ex_mem_pc_plus4 :
                                                            ex_mem_alu_result;

// muxes de forwarding sobre los operandos
assign alu_a = (forward_a == `FW_EX_MEM) ? ex_mem_fwd_data :
               (forward_a == `FW_MEM_WB) ? wb_write_data  : id_ex_rs1_data;

assign fwd_b = (forward_b == `FW_EX_MEM) ? ex_mem_fwd_data :
               (forward_b == `FW_MEM_WB) ? wb_write_data  : id_ex_rs2_data;

// mux registro / inmediato
assign alu_b = id_ex_alu_src ? id_ex_imm : fwd_b;

alu_control alu_ctrl_unit (
    .alu_op    (id_ex_alu_op),
    .funct3    (id_ex_funct3),
    .funct7_5  (id_ex_funct7_5),
    .alu_ctrl  (alu_ctrl)
);

alu main_alu (
    .in_a       (alu_a),
    .in_b       (alu_b),
    .in_op      (alu_ctrl),
    .out_result (alu_result),
    .out_zero   (alu_zero)
);

// ---- resolucion de saltos y branches (en EX) ----
assign pc_imm_target = id_ex_pc + id_ex_imm;               // branch
assign take_branch   = id_ex_branch &&
                       (id_ex_funct3[0] ? !alu_zero : alu_zero);  // La pregunta del if es: la instruccion es BNE?

assign pc_src = take_branch || id_ex_is_jalr;

// jalr: target = (rs1 + imm) con bit0 en 0 -> justo lo que calcula la ALU
assign jump_target = id_ex_is_jalr ? {alu_result[31:1], 1'b0} : pc_imm_target;

// ============================ Latch EX/MEM ================================
ex_mem latch_ex_mem (
    .clk             (clk),
    .reset           (reset),
    .enable          (cpu_enable),
    .alu_result_in   (alu_result),
    .rs2_data_in     (fwd_b),               // dato del store (forwardeado)
    .rs2_in          (id_ex_rs2),
    .rd_in           (id_ex_rd),
    .pc_in           (id_ex_pc),
    .pc_plus4_in     (id_ex_pc_plus4),
    .funct3_in       (id_ex_funct3),
    .valid_in        (id_ex_valid),
    .mem_read_in     (id_ex_mem_read),
    .mem_write_in    (id_ex_mem_write),
    .reg_write_in    (id_ex_reg_write),
    .mem_to_reg_in   (id_ex_mem_to_reg),
    .halt_in         (id_ex_halt),
    .alu_result_out  (ex_mem_alu_result),
    .rs2_data_out    (ex_mem_rs2_data),
    .rs2_out         (ex_mem_rs2),
    .rd_out          (ex_mem_rd),
    .pc_out          (ex_mem_pc),
    .pc_plus4_out    (ex_mem_pc_plus4),
    .funct3_out      (ex_mem_funct3),
    .valid_out       (ex_mem_valid),
    .mem_read_out    (ex_mem_mem_read),
    .mem_write_out   (ex_mem_mem_write),
    .reg_write_out   (ex_mem_reg_write),
    .mem_to_reg_out  (ex_mem_mem_to_reg),
    .halt_out        (ex_mem_halt)
);

// ==========================================================================
// ============================ ETAPA MEM ===================================
// ==========================================================================
// Forwarding MEM/WB -> MEM: cubre "lw x5 .. ; sw x5, .." pegados, donde el
// dato del store recien esta disponible cuando el load llega a WB.
assign store_fwd  = wb_reg_write && (wb_rd != 5'd0) &&
                    (wb_rd == ex_mem_rs2);
assign store_data = store_fwd ? wb_write_data : ex_mem_rs2_data;

// la debug unit pide palabras 32..63 -> direccion de byte = (idx-32)*4
assign dmem_debug_byte_addr = {22'd0, (debug_addr - 8'd32), 2'b00};

data_memory #(.DEPTH_BYTES(DMEM_DEPTH)) dmem (
    .clk          (clk),
    .clock_enable (cpu_enable),
    .addr         (ex_mem_alu_result),
    .wdata        (store_data),
    .mem_read     (ex_mem_mem_read),
    .mem_write    (ex_mem_mem_write),
    .funct3       (ex_mem_funct3),
    .rdata        (dmem_rdata),
    .debug_addr   (dmem_debug_byte_addr),
    .debug_rdata  (dmem_debug_rdata),
    .debug_we     (dmem_debug_we),
    .debug_waddr  (dmem_debug_waddr),
    .debug_wdata  (dmem_debug_wdata)
);

// ============================ Latch MEM/WB ================================
mem_wb latch_mem_wb (
    .clk             (clk),
    .reset           (reset),
    .enable          (cpu_enable),
    .alu_result_in   (ex_mem_alu_result),
    .mem_data_in     (dmem_rdata),
    .pc_in           (ex_mem_pc),
    .pc_plus4_in     (ex_mem_pc_plus4),
    .rd_in           (ex_mem_rd),
    .valid_in        (ex_mem_valid),
    .reg_write_in    (ex_mem_reg_write),
    .mem_to_reg_in   (ex_mem_mem_to_reg),
    .halt_in         (ex_mem_halt),
    .alu_result_out  (mem_wb_alu_result),
    .mem_data_out    (mem_wb_mem_data),
    .pc_out          (mem_wb_pc),
    .pc_plus4_out    (mem_wb_pc_plus4),
    .rd_out          (mem_wb_rd),
    .valid_out       (mem_wb_valid),
    .reg_write_out   (mem_wb_reg_write),
    .mem_to_reg_out  (mem_wb_mem_to_reg),
    .halt_out        (mem_wb_halt)
);

// ==========================================================================
// ============================ ETAPA WB ====================================
// ==========================================================================
assign wb_write_data = (mem_wb_mem_to_reg == `MTR_ALU) ? mem_wb_alu_result :
                       (mem_wb_mem_to_reg == `MTR_MEM) ? mem_wb_mem_data  :
                                                      mem_wb_pc_plus4; // jal/jalr
assign wb_rd        = mem_wb_rd;
assign wb_reg_write = mem_wb_reg_write;

// el programa termina cuando HALT llego a WB: ahi el pipeline ya dreno
assign halt_done = mem_wb_halt || halted;

always @(posedge clk) begin
    if (reset)
        halted <= 1'b0;
    else if (mem_wb_halt)
        halted <= 1'b1;
end

// ==========================================================================
// ==================== MUX DE LECTURA PARA DEBUG UNIT ======================
// ==========================================================================
always @(*) begin
    if (debug_addr >= `DEB_MAP_REGS_ADDR_LO && debug_addr <= `DEB_MAP_REGS_ADDR_HI)
        debug_data = rf_debug_data;
    else if (debug_addr >= `DEB_MAP_MEM_ADDR_LO && debug_addr <= `DEB_MAP_MEM_ADDR_HI)
        debug_data = dmem_debug_rdata;
    else begin
        case (debug_addr)
            `DEB_MAP_PC:   debug_data = pc;
            `DEB_MAP_IF_ID_PC:   debug_data = {if_id_valid, if_id_pc[30:0]};
            `DEB_MAP_IF_ID_INST:   debug_data = if_id_instr;
            `DEB_MAP_ID_EX_PC:   debug_data = {id_ex_valid, id_ex_pc[30:0]};
            `DEB_MAP_ID_EX_RS1:   debug_data = id_ex_rs1_data;
            `DEB_MAP_ID_EX_RS2:   debug_data = id_ex_rs2_data;
            `DEB_MAP_ID_EX_IMM:   debug_data = id_ex_imm;
            `DEB_MAP_ID_EX_CTRL:   debug_data = {19'd0,
                                   id_ex_halt, id_ex_is_jalr, id_ex_jump,
                                   id_ex_branch, id_ex_mem_to_reg,
                                   id_ex_reg_write, id_ex_mem_write,
                                   id_ex_mem_read, id_ex_alu_src, id_ex_alu_op};
            `DEB_MAP_EX_MEM_ALU:   debug_data = ex_mem_alu_result;
            `DEB_MAP_EX_MEM_STR:   debug_data = ex_mem_rs2_data;
            `DEB_MAP_EX_MEM_CTRL:   debug_data = {22'd0, ex_mem_rd,
                                   ex_mem_halt, ex_mem_mem_to_reg,
                                   ex_mem_reg_write, ex_mem_mem_write,
                                   ex_mem_mem_read};
            `DEB_MAP_MEM_WB_ALU:   debug_data = mem_wb_alu_result;
            `DEB_MAP_MEM_WB_MEM:   debug_data = mem_wb_mem_data;
            `DEB_MAP_WB:   debug_data = wb_write_data;
            `DEB_MAP_EX_MEM_PC:   debug_data = {ex_mem_valid, ex_mem_pc[30:0]};
            `DEB_MAP_MEM_WB_PC:   debug_data = {mem_wb_valid, mem_wb_pc[30:0]};
            default: debug_data = 32'hDEAD_BEEF;
        endcase
    end
end

endmodule

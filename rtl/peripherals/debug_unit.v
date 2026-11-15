`timescale 1ns / 1ps
// ============================================================================
// DEBUG UNIT
//
// FSM que maneja todo el sistema desde la PC por UART. Comandos (1 byte):
//
//   'L' (0x4C) LOAD:  cargar programa. Protocolo:
//             - 4 bytes: cantidad de instrucciones N (LSB primero)
//             - N*4 bytes: las instrucciones (LSB primero cada una)
//             Al terminar, limpia la dmem y resetea el procesador
//             (PC=0, pipeline vacio, regfile en 0).
//   'C' (0x43) CONTINUO: limpia la dmem, resetea el procesador y corre hasta
//             el HALT; despues manda automaticamente el dump completo.
//   'S' (0x53) STEP:   ejecuta UN ciclo de clock y manda el dump. Si el
//             procesador ya esta detenido en HALT, solo manda el dump.
//   'D' (0x44) DUMP:   manda el dump sin ejecutar nada.
//   'R' (0x52) RESET:  limpia la dmem y resetea el procesador
//             (PC=0, latches en NOP, regfile en 0).
//
// DUMP: serie de palabras de 32 bits, LSB primero:
//   palabras  0..31 -> registros x0..x31
//   palabras 32..63 -> memoria de datos (primeras 32 palabras)
//   palabras 64..77 -> PC y latches del pipeline (ver processor.v)
//
// IMPORTANTE: el clock del procesador NUNCA se corta (consigna). Lo que se
// maneja es clock_enable:
//   - continuo: queda en 1 hasta que halt_done avisa que HALT llego a WB
//   - step:     es un pulso de EXACTAMENTE 1 ciclo
// ============================================================================
module debug_unit #(
    parameter DUMP_WORDS = 78,
    parameter DMEM_WORDS = 256
)(
    input             clk,
    input             reset,
    // UART RX
    input      [7:0]  rx_data,
    input             rx_done,
    // UART TX
    output reg [7:0]  tx_data,
    output reg        tx_start,
    input             tx_done,
    // control del procesador
    output reg        proc_reset,
    output reg        clock_enable,
    input             halt_done,
    // escritura de la memoria de instrucciones
    output reg        imem_we,
    output reg [31:0] imem_waddr,
    output reg [31:0] imem_wdata,
    // lectura de estado
    output reg [7:0]  debug_addr,
    input      [31:0] debug_data,
    // limpieza de la memoria de datos
    output reg        dmem_we,
    output reg [31:0] dmem_waddr,
    output reg [31:0] dmem_wdata
);

// ------------------------- comandos -------------------------
localparam CMD_LOAD = 8'h4C;   // 'L'
localparam CMD_CONT = 8'h43;   // 'C'
localparam CMD_STEP = 8'h53;   // 'S'
localparam CMD_DUMP = 8'h44;   // 'D'
localparam CMD_RST  = 8'h52;   // 'R'

// ------------------------- estados --------------------------
localparam ST_IDLE       = 4'd0;   // esperando un comando por UART
localparam ST_LOAD_N     = 4'd1;   // recibiendo los 4 bytes de N
localparam ST_LOAD_DATA  = 4'd2;   // recibiendo el programa
localparam ST_RUN_CONT   = 4'd3;   // corriendo programa continuo
localparam ST_STEP       = 4'd4;   // corriendo un ciclo del programa
localparam ST_DUMP_LATCH = 4'd5;   // captura la palabra a enviar
localparam ST_DUMP_SEND  = 4'd6;   // dispara el envio de un byte
localparam ST_DUMP_WAIT  = 4'd7;   // espera tx_done
localparam ST_CLEAR      = 4'd8;   // limpia dmem y resetea la CPU

reg [3:0]  state;
reg [31:0] instr_count;     // instrucciones que faltan recibir (N)
reg [31:0] load_addr;       // direccion (palabra) donde escribir
reg [1:0]  byte_idx;        // byte actual dentro de una palabra
reg [23:0] load_shift;      // bytes ya recibidos de la palabra en carga
reg [7:0]  word_idx;        // palabra actual del dump
reg [31:0] tx_shift;        // palabra que se esta transmitiendo
reg [2:0]  n_bytes;         // contador de bytes de N recibidos
reg [31:0] clear_addr;      // palabra actual de la limpieza de dmem
reg        after_clear_run; // al terminar de limpiar, arrancar continuo

always @(posedge clk) begin
    if (reset) begin
        state        <= ST_IDLE;
        tx_data      <= 8'd0;
        tx_start     <= 1'b0;
        proc_reset   <= 1'b0;
        clock_enable <= 1'b0;
        imem_we      <= 1'b0;
        imem_waddr   <= 32'd0;
        imem_wdata   <= 32'd0;
        debug_addr   <= 8'd0;
        instr_count  <= 32'd0;
        load_addr    <= 32'd0;
        byte_idx     <= 2'd0;
        load_shift   <= 24'd0;
        word_idx     <= 8'd0;
        tx_shift     <= 32'd0;
        n_bytes      <= 2'd0;
        clear_addr   <= 32'd0;
        after_clear_run <= 1'b0;
        dmem_we      <= 1'b0;
        dmem_waddr   <= 32'd0;
        dmem_wdata   <= 32'd0;
    end else begin
        // valores por defecto en cada ciclo (se pisan segun el estado)
        tx_start   <= 1'b0;
        proc_reset <= 1'b0;
        imem_we    <= 1'b0;
        dmem_we    <= 1'b0;

        case (state)
            // -------------------- espera de comando --------------------
            ST_IDLE: begin
                clock_enable <= 1'b0;
                if (rx_done) begin
                    case (rx_data)
                        CMD_LOAD: begin
                            n_bytes     <= 5'd0;
                            instr_count <= 32'd0;
                            state       <= ST_LOAD_N;
                        end
                        CMD_CONT: begin
                            clear_addr      <= 32'd0;
                            after_clear_run <= 1'b1;
                            state           <= ST_CLEAR;
                        end
                        CMD_STEP: begin
                            if (halt_done) begin
                                word_idx   <= 8'd0;
                                debug_addr <= 8'd0;
                                state      <= ST_DUMP_LATCH;
                            end else begin
                                // clock_enable en 1 durante el proximo ciclo:
                                // el datapath avanza UN solo flanco
                                clock_enable <= 1'b1;
                                state        <= ST_STEP;
                            end
                        end
                        CMD_DUMP: begin
                            word_idx   <= 8'd0;
                            debug_addr <= 8'd0;
                            state      <= ST_DUMP_LATCH;
                        end
                        CMD_RST: begin
                            clear_addr      <= 32'd0;
                            after_clear_run <= 1'b0;
                            state           <= ST_CLEAR;
                        end
                        default: ; // comando desconocido: ignorar
                    endcase
                end
            end

            // ------------- recibir N (4 bytes, LSB primero) -------------
            ST_LOAD_N: begin
                if (rx_done) begin
                    // Queda instr_count = {rx[3], rx[2], rx[1], rx[0]}
                    instr_count <= {rx_data, instr_count[31:8]};
                    n_bytes     <= n_bytes + 1;
                    if (n_bytes == 2'd3) begin
                        load_addr  <= 32'd0;
                        byte_idx   <= 2'd0;
                        load_shift <= 24'd0;
                        state      <= ST_LOAD_DATA;
                    end
                end
            end

            // ------- recibir el programa y escribirlo en la imem -------
            ST_LOAD_DATA: begin
                if (rx_done) begin
                    if (byte_idx == 2'd3) begin
                        // llego el 4to byte: palabra completa -> escribir
                        imem_we    <= 1'b1;
                        imem_waddr <= load_addr;
                        imem_wdata <= {rx_data, load_shift};
                        load_addr  <= load_addr + 1;
                        byte_idx   <= 2'd0;
                        load_shift <= 24'd0;
                        if (instr_count == 32'd1) begin
                            clear_addr      <= 32'd0;
                            after_clear_run <= 1'b0;
                            state           <= ST_CLEAR;   // fin de carga: limpia y resetea
                        end
                        instr_count <= instr_count - 1;
                    end else begin
                        load_shift <= {rx_data, load_shift[23:8]};
                        byte_idx   <= byte_idx + 1;
                    end
                end
            end

            // ------------------ ejecucion continua ----------------------
            ST_RUN_CONT: begin
                clock_enable <= 1'b1;
                if (halt_done) begin
                    clock_enable <= 1'b0;
                    word_idx     <= 8'd0;
                    debug_addr   <= 8'd0;
                    state        <= ST_DUMP_LATCH;
                end
            end

            // ------------------ ejecucion paso a paso -------------------
            // Se llega aca con clock_enable = 1 (lo puso ST_IDLE). Durante
            // este ciclo el procesador avanza un flanco. Al salir se baja.
            ST_STEP: begin
                clock_enable <= 1'b0;
                word_idx     <= 8'd0;
                debug_addr   <= 8'd0;
                state        <= ST_DUMP_LATCH;
            end

            // ---------------------- envio del dump ----------------------
            ST_DUMP_LATCH: begin
                // debug_data ya es valido para debug_addr: lo capturamos
                tx_shift <= debug_data;
                byte_idx <= 2'd0;
                state    <= ST_DUMP_SEND;
            end

            ST_DUMP_SEND: begin
                tx_data  <= tx_shift[7:0];   // LSB primero
                tx_start <= 1'b1;
                state    <= ST_DUMP_WAIT;
            end

            ST_DUMP_WAIT: begin
                if (tx_done) begin
                    tx_shift <= {8'd0, tx_shift[31:8]};   // proximo byte
                    if (byte_idx == 2'd3) begin
                        // termino la palabra
                        if (word_idx == DUMP_WORDS - 1) begin
                            state <= ST_IDLE;             // termino el dump
                        end else begin
                            // siguiente palabra
                            word_idx   <= word_idx + 1;
                            debug_addr <= debug_addr + 1;
                            state      <= ST_DUMP_LATCH;
                        end
                    end else begin
                        // siguiente byte
                        byte_idx <= byte_idx + 1;
                        state    <= ST_DUMP_SEND;
                    end
                end
            end

            // ------------- limpieza de dmem + reset de CPU --------------
            ST_CLEAR: begin
                proc_reset   <= 1'b1;
                clock_enable <= 1'b0;
                if (clear_addr == DMEM_WORDS) begin
                    dmem_we <= 1'b0;
                    if (after_clear_run)
                        state <= ST_RUN_CONT;
                    else
                        state <= ST_IDLE;
                end else begin
                    dmem_we    <= 1'b1;
                    dmem_waddr <= clear_addr;
                    dmem_wdata <= 32'd0;
                    clear_addr <= clear_addr + 1;
                end
            end

            default: state <= ST_IDLE;
        endcase
    end
end

endmodule

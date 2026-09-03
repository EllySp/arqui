`timescale 1ns / 1ps
// ============================================================================
// UART TX - mismo modulo del TP2 (sin tocar: ya esta probado)
// Transmite 8 bits, sin paridad, 1 stop bit. s_tick = 16 ticks por bit.
// ============================================================================
module uart_tx #(
    parameter DATA_BITS = 8,
    parameter SB_TICK = 16
) (
    input clk,
    input reset,
    input [DATA_BITS-1:0] d_in,
    input tx_start,
    input s_tick,
    output reg tx_data,
    output reg tx_done_tick
);

    localparam [1:0]
        ST_IDLE  = 2'b00,
        ST_START = 2'b01,
        ST_DATA  = 2'b10,
        ST_STOP  = 2'b11;

    reg [1:0] state_reg;
    reg [3:0] s_tick_counter_reg;
    reg [2:0] bit_index_reg;

    reg [1:0] next_state;
    reg [3:0] next_s_tick_counter;
    reg [3:0] next_bit_index;

    always @(posedge clk) begin
        if (reset) begin
            state_reg          <= ST_IDLE;
            s_tick_counter_reg <= 0;
            bit_index_reg      <= 0;
        end else begin
            state_reg          <= next_state;
            s_tick_counter_reg <= next_s_tick_counter;
            bit_index_reg      <= next_bit_index;
        end
    end

    always @(*) begin
        next_state          = state_reg;
        next_s_tick_counter = s_tick_counter_reg;
        next_bit_index      = bit_index_reg;

        tx_data             = 1'b1;
        tx_done_tick        = 1'b0;

        case (state_reg)
            ST_IDLE: begin
                tx_data = 1'b1;
                if (tx_start == 1) begin
                    next_state          = ST_START;
                    next_s_tick_counter = 0;
                    next_bit_index      = 0;
                end
            end

            ST_START: begin
                tx_data = 1'b0;
                if (s_tick == 1) begin
                    if (s_tick_counter_reg == SB_TICK-1) begin
                        next_state          = ST_DATA;
                        next_s_tick_counter = 0;
                    end else begin
                        next_s_tick_counter = s_tick_counter_reg + 1;
                    end
                end
            end

            ST_DATA: begin
                tx_data = d_in[bit_index_reg];
                if (s_tick == 1) begin
                    if (s_tick_counter_reg == SB_TICK-1) begin
                        next_s_tick_counter = 0;
                        if (bit_index_reg == DATA_BITS - 1) begin
                            next_state = ST_STOP;
                            next_bit_index = 0;
                        end else begin
                            next_bit_index = bit_index_reg + 1;
                        end
                    end else begin
                        next_s_tick_counter = s_tick_counter_reg + 1;
                    end
                end
            end

            ST_STOP: begin
                tx_data = 1'b1;
                if (s_tick == 1) begin
                    if (s_tick_counter_reg == SB_TICK-1) begin
                        next_state   = ST_IDLE;
                        tx_done_tick = 1'b1;
                    end else begin
                        next_s_tick_counter = s_tick_counter_reg + 1;
                    end
                end
            end
        endcase
    end

endmodule

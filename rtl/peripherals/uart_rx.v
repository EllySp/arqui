`timescale 1ns / 1ps
// ============================================================================
// UART RX - mismo modulo del TP2
// Recibe 8 bits, sin paridad, 1 stop bit. s_tick = 16 ticks por bit.
// ============================================================================
module uart_rx #(
    parameter DATA_BITS = 8,
    parameter SB_TICK = 16
) (
    input clk,
    input reset,
    input rx_in,
    input s_tick,
    output reg [DATA_BITS-1:0] rx_data,
    output reg rx_done_tick
);

    localparam [1:0]
        ST_IDLE  = 2'b00,
        ST_START = 2'b01,
        ST_DATA  = 2'b10,
        ST_STOP  = 2'b11;

    reg [1:0] state_reg;
    reg [3:0] s_tick_counter_reg;
    reg [3:0] bit_index_reg;
    reg [DATA_BITS-1:0] data_reg;

    reg [1:0] next_state;
    reg [3:0] next_s_tick_counter;
    reg [3:0] next_bit_index;
    reg [DATA_BITS-1:0] next_data;
    reg next_rx_done_tick;

    always @(posedge clk) begin
        if (reset) begin
            state_reg          <= ST_IDLE;
            s_tick_counter_reg <= 0;
            bit_index_reg      <= 0;
            data_reg           <= 0;
            rx_done_tick       <= 0;
        end else begin
            state_reg          <= next_state;
            s_tick_counter_reg <= next_s_tick_counter;
            bit_index_reg      <= next_bit_index;
            data_reg           <= next_data;
            rx_done_tick       <= next_rx_done_tick;
        end
    end

    always @(*) begin
        next_state          = state_reg;
        next_s_tick_counter = s_tick_counter_reg;
        next_bit_index      = bit_index_reg;
        next_data           = data_reg;
        next_rx_done_tick   = 1'b0;

        rx_data             = data_reg;
        case (state_reg)
            ST_IDLE: begin
                if (rx_in == 1'b0) begin
                    next_state          = ST_START;
                    next_s_tick_counter = 0;
                end
            end

            ST_START: begin
                if (s_tick == 1) begin
                    if (s_tick_counter_reg == (SB_TICK/2) - 1) begin
                        if (rx_in == 1'b0) begin
                            next_state          = ST_DATA;
                            next_s_tick_counter = 0;
                            next_bit_index      = 0;
                        end else begin
                            next_state = ST_IDLE;
                        end
                    end else begin
                        next_s_tick_counter = s_tick_counter_reg + 1;
                    end
                end
            end

            ST_DATA: begin
                if (s_tick == 1) begin
                    if (s_tick_counter_reg == SB_TICK - 1) begin
                        next_s_tick_counter = 0;
                        next_data[bit_index_reg] = rx_in;
                        if (bit_index_reg == DATA_BITS - 1) begin
                            next_state = ST_STOP;
                        end else begin
                            next_bit_index = bit_index_reg + 1;
                        end
                    end else begin
                        next_s_tick_counter = s_tick_counter_reg + 1;
                    end
                end
            end

            ST_STOP: begin
                if (s_tick == 1) begin
                    if (s_tick_counter_reg == SB_TICK - 1) begin
                        if (rx_in == 1'b1) begin
                            next_rx_done_tick = 1'b1;
                        end
                        next_state = ST_IDLE;
                    end else begin
                        next_s_tick_counter = s_tick_counter_reg + 1;
                    end
                end
            end
        endcase
    end

endmodule

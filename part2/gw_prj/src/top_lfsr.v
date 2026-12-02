`timescale 1ns/1ps

module top_lfsr #(
    parameter integer SECOND_CYCLES = 27_000_000,
    parameter integer DEBOUNCE_CYCLES = 270_000
) (
    input  wire clk,
    input  wire s0_n,
    input  wire s1_n,
    input  wire s2_n,
    output wire serial_data,
    output wire shift_clk,
    output wire latch,
    output wire led
);

    localparam [10:0] SEED = 11'd1305;
    localparam TIMER_WIDTH = (SECOND_CYCLES > 1) ? $clog2(SECOND_CYCLES) : 1;
    localparam [TIMER_WIDTH-1:0] LAST_CYCLE = SECOND_CYCLES - 1;

    reg [10:0] lfsr = SEED;
    reg [TIMER_WIDTH-1:0] second_count = 0;
    reg paused = 1'b0;

    wire next_press;
    wire reset_press;
    wire pause_press;
    wire timer_done = second_count == LAST_CYCLE;
    wire running = !paused && !pause_press;
    assign led = lfsr == SEED;

    button #(.STABLE_CYCLES(DEBOUNCE_CYCLES)) next_button (
        .clk(clk), .button_n(s0_n), .pressed(next_press)
    );
    button #(.STABLE_CYCLES(DEBOUNCE_CYCLES)) reset_button (
        .clk(clk), .button_n(s1_n), .pressed(reset_press)
    );
    button #(.STABLE_CYCLES(DEBOUNCE_CYCLES)) pause_button (
        .clk(clk), .button_n(s2_n), .pressed(pause_press)
    );

    always @(posedge clk) begin
        if (pause_press)
            paused <= !paused;

        if (reset_press) begin
            lfsr <= SEED;
            second_count <= 0;
        end else if (next_press || (running && timer_done)) begin
            // Отводы 11 и 9, сдвиг влево.
            lfsr <= {lfsr[9:0], lfsr[10] ^ lfsr[8]};
            second_count <= 0;
        end else if (running) begin
            second_count <= second_count + 1'b1;
        end
    end

    top #(
        .HIDE_LEADING_ZERO(1'b1),
        .BLANK_BETWEEN_DIGITS(1'b1)
    ) display (
        .clk(clk),
        .display_value({17'd0, lfsr}),
        .serial_data(serial_data),
        .shift_clk(shift_clk),
        .latch(latch),
        .ready()
    );

endmodule

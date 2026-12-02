`timescale 1ns/1ps

module button #(
    parameter integer STABLE_CYCLES = 270_000
) (
    input  wire clk,
    input  wire button_n,
    output reg  pressed = 1'b0
);

    localparam COUNTER_WIDTH = (STABLE_CYCLES > 1) ? $clog2(STABLE_CYCLES) : 1;
    localparam [COUNTER_WIDTH-1:0] LAST_CYCLE = STABLE_CYCLES - 1;
    reg [COUNTER_WIDTH-1:0] stable_count = 0;
    reg button_meta = 1'b1;
    reg button_sync = 1'b1;
    reg stable_n = 1'b1;

    always @(posedge clk) begin
        button_meta <= button_n;
        button_sync <= button_meta;
        pressed <= 1'b0;

        if (button_sync == stable_n) begin
            stable_count <= 0;
        end else if (stable_count == LAST_CYCLE) begin
            stable_n <= button_sync;
            stable_count <= 0;
            pressed <= !button_sync;
        end else begin
            stable_count <= stable_count + 1'b1;
        end
    end

endmodule
